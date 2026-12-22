import type { D1Database } from "@cloudflare/workers-types";
import { captures, transactions } from "@trace/db";
import { type Capture, type CaptureItem, type CaptureReason, type RereadItem, type RereadResult, type SyncResult } from "@trace/shared/captures";
import { newId } from "@trace/shared/id";
import { and, eq, gte, inArray, lt, lte, ne, sql } from "drizzle-orm";
import { createDb } from "../../lib/db";
import { GUARD_MISSED, isGuardMissed } from "../../lib/saves";
import { log } from "../../lib/telemetry/log";
import { recordFormats } from "./captures.formats";
import { type Db, type DecisionContext, decide, decisionContext, decisionReads, mergeRead, parsedColumns, transactionRow } from "./capture-decision";
import { CROSS_CHANNEL_WINDOW_MS, type DuplicateCandidate, findCrossChannelDuplicate, isBetterRead, uniqueByHash } from "./captures.utils";

// Capture ingest (ADR 0025): one batch from the phone, one D1 batch of reads
// and one of writes. Each message becomes a transaction, waits in Review, or
// is a duplicate.

type CaptureRow = typeof captures.$inferSelect;

export function toCapture(r: CaptureRow): Capture {
  return {
    id: r.id,
    channel: r.channel,
    sender: r.sender,
    packageName: r.packageName,
    receivedAt: r.receivedAt,
    localDate: r.localDate,
    type: r.type ?? null,
    amount: r.amount ?? null,
    currency: r.currency ?? null,
    last4: r.last4 ?? null,
    merchant: r.merchant ?? null,
    bankName: r.bankName ?? null,
    reason: r.reason ?? null,
    accountId: r.accountId ?? null,
    transactionId: r.transactionId ?? null,
    suggestedToAccountId: null,
  };
}

const toCandidate = (c: CaptureRow): DuplicateCandidate => ({
  id: c.id,
  channel: c.channel,
  receivedAt: c.receivedAt,
  type: c.type ?? null,
  amount: c.amount ?? null,
  last4: c.last4 ?? null,
  merchant: c.merchant ?? null,
  ref: c.ref ?? null,
  transactionId: c.transactionId ?? null,
});

export async function syncCaptures(d1: D1Database, userId: string, items: CaptureItem[]): Promise<SyncResult[]> {
  const unique = uniqueByHash(items);
  const db = createDb(d1);
  const times = items.map((i) => i.receivedAt);
  const [seenByHash, seenById, nearby, ...rows] = await db.batch([
    db.select().from(captures).where(and(eq(captures.userId, userId), inArray(captures.contentHash, unique.map((i) => i.contentHash)))),
    db.select().from(captures).where(inArray(captures.id, items.map((i) => i.id))),
    // Captures close in time: the other channel's copy of the same payment (an SMS and a notification). Index: user, status, received_at.
    db
      .select()
      .from(captures)
      .where(
        and(
          eq(captures.userId, userId),
          ne(captures.status, "discarded"),
          gte(captures.receivedAt, Math.min(...times) - CROSS_CHANNEL_WINDOW_MS),
          lte(captures.receivedAt, Math.max(...times) + CROSS_CHANNEL_WINDOW_MS),
        ),
      ),
    ...decisionReads(db, userId),
  ]);
  const ctx = decisionContext(rows);
  const candidates: DuplicateCandidate[] = nearby.map(toCandidate);
  const byHash = new Map(seenByHash.map((c) => [c.contentHash, c]));
  const byId = new Map(seenById.filter((c) => c.userId === userId).map((c) => [c.id, c]));
  // An id that already belongs to someone else is refused, never reused.
  const foreign = new Set(seenById.filter((c) => c.userId !== userId).map((c) => c.id));
  const results = new Map<string, SyncResult>();
  const unmatched: { item: CaptureItem; reason: CaptureReason }[] = [];
  const captureRows: (typeof captures.$inferInsert)[] = [];
  const txRows: (typeof transactions.$inferInsert)[] = [];
  const supersede: { id: string; transactionId: string }[] = [];

  for (const item of items) {
    if (foreign.has(item.id)) {
      results.set(item.id, { id: item.id, outcome: "rejected", reason: null, transactionId: null });
      continue;
    }
    // A retry of something already stored: answer as before.
    const known = byId.get(item.id);
    if (known) {
      // A discarded row with no reason is a copy of a payment already kept (below), not one the person removed.
      if (known.status === "discarded" && !known.reason) {
        results.set(item.id, { id: item.id, outcome: "duplicate", reason: null, transactionId: known.transactionId ?? null });
        continue;
      }
      results.set(item.id, { id: item.id, outcome: known.transactionId ? "created" : "queued", reason: known.reason ?? null, transactionId: known.transactionId ?? null });
      continue;
    }
    const dupe = byHash.get(item.contentHash);
    if (dupe || !unique.includes(item)) {
      results.set(item.id, { id: item.id, outcome: "duplicate", reason: null, transactionId: dupe?.transactionId ?? null });
      continue;
    }
    // The same payment already kept from the other channel: keep one. The copy is stored (discarded, no reason) so a
    // retry answers the same and the content hash is known, but it never becomes a transaction or a Review item.
    // Exception, the better read wins: an earlier copy still waiting in Review while this one would be booked by
    // itself is the copy that gets discarded, and this one is booked.
    const p = item.parse;
    const d = decide(ctx, p);
    const twin = findCrossChannelDuplicate(candidates, item);
    if (twin && !(d.create && !twin.transactionId)) {
      captureRows.push({
        id: item.id,
        userId,
        channel: item.channel,
        sender: item.sender,
        packageName: item.packageName,
        contentHash: item.contentHash,
        receivedAt: item.receivedAt,
        localDate: item.localDate,
        ...parsedColumns(item.parse, item.parse.parserVersion),
        reason: null,
        accountId: null,
        transactionId: twin.transactionId,
        status: "discarded",
      });
      results.set(item.id, { id: item.id, outcome: "duplicate", reason: null, transactionId: twin.transactionId });
      continue;
    }
    const transactionId = d.create ? newId() : null;
    if (transactionId) txRows.push(transactionRow(userId, transactionId, item, p, d));
    if (twin && transactionId) {
      // The earlier waiting copy becomes the duplicate: out of Review, pointing at the booked payment.
      const inBatch = captureRows.find((c) => c.id === twin.id);
      if (inBatch) Object.assign(inBatch, { status: "discarded", reason: null, accountId: null, transactionId });
      else supersede.push({ id: twin.id, transactionId });
      candidates.splice(candidates.findIndex((c) => c.id === twin.id), 1);
    }
    captureRows.push({
      id: item.id,
      userId,
      channel: item.channel,
      sender: item.sender,
      packageName: item.packageName,
      contentHash: item.contentHash,
      receivedAt: item.receivedAt,
      localDate: item.localDate,
      ...parsedColumns(p, p.parserVersion),
      reason: d.create ? null : d.reason,
      accountId: d.accountId,
      transactionId,
      status: d.create ? "resolved" : "pending",
    });
    candidates.push({ id: item.id, channel: item.channel, receivedAt: item.receivedAt, type: p.type, amount: p.amount, last4: p.last4, merchant: p.merchant, ref: p.ref, transactionId });
    if (!d.create) unmatched.push({ item, reason: d.reason });
    results.set(item.id, { id: item.id, outcome: d.create ? "created" : "queued", reason: d.create ? null : d.reason, transactionId });
  }

  const writes = [
    // No "on conflict do nothing": a clash (two syncs racing) fails the whole
    // batch, which D1 runs as one transaction, and the phone simply retries.
    // One insert per capture: a multi-row insert of 50 captures would pass D1's 100 bound values per statement.
    ...captureRows.map((c) => db.insert(captures).values(c)),
    ...txRows.map((t) => db.insert(transactions).values(t)),
    ...supersede.map((x) =>
      db
        .update(captures)
        .set({ status: "discarded", reason: null, accountId: null, transactionId: x.transactionId, updatedAt: Date.now() })
        .where(and(eq(captures.id, x.id), eq(captures.userId, userId), eq(captures.status, "pending"))),
    ),
  ];
  const [first, ...rest] = writes;
  if (first) await db.batch([first, ...rest]);
  await recordFormats(d1, unmatched);
  return items.map((i) => results.get(i.id)!);
}

/** How many times a re-read plans again when a capture changed between its read and its write. */
const REREAD_TRIES = 3;

/**
 * A newer parser's reads of captures waiting in Review (ADR 0027 amendment). Each read that is newer and
 * better than the stored one replaces the parsed columns and goes through the same decision as sync: it
 * makes the transaction, or the capture keeps waiting with the new reason. Anything else (not yours, not
 * found, no longer waiting, same or older parser, not a better read) is skipped and nothing changes. One
 * D1 batch of reads and one of writes.
 */
export async function rereadCaptures(d1: D1Database, userId: string, items: RereadItem[]): Promise<RereadResult[]> {
  const db = createDb(d1);
  const ids = items.map((i) => i.captureId);
  // Scoped by user: another person's capture is simply not found, so it is skipped like a missing one.
  const owned = () => db.select().from(captures).where(and(eq(captures.userId, userId), inArray(captures.id, ids)));
  // The other channel's copies of the same payments, as in sync, but the window comes from the stored times of
  // the named captures (primary-key lookups, no extra round trip; the ids go in as one JSON value, because a
  // statement may bind only 100 values). Index: user, status, received_at.
  const idList = JSON.stringify(ids);
  const ownedTime = (fn: "min" | "max") => sql`(select ${sql.raw(fn)}(${captures.receivedAt}) from ${captures} where ${captures.userId} = ${userId} and ${captures.id} in (select value from json_each(${idList})))`;
  const nearby = () =>
    db
      .select()
      .from(captures)
      .where(
        and(
          eq(captures.userId, userId),
          ne(captures.status, "discarded"),
          gte(captures.receivedAt, sql`${ownedTime("min")} - ${CROSS_CHANNEL_WINDOW_MS}`),
          lte(captures.receivedAt, sql`${ownedTime("max")} + ${CROSS_CHANNEL_WINDOW_MS}`),
        ),
      );
  const [stored, near, ...rows] = await db.batch([owned(), nearby(), ...decisionReads(db, userId)]);
  const ctx = decisionContext(rows);
  let current = stored;
  let candidates = near.map(toCandidate);
  for (let attempt = 1; ; attempt++) {
    try {
      const results = await applyRereads(db, userId, ctx, items, current, candidates);
      const count = (o: RereadResult["outcome"]) => results.filter((r) => r.outcome === o).length;
      log("info", "capture.reread", { items: items.length, created: count("created"), queued: count("queued"), duplicate: count("duplicate"), skipped: count("skipped") }, { anonymous: true });
      return results;
    } catch (error) {
      // A capture changed after the read (resolved, discarded or re-read on another request): the batch
      // stopped at its guard and wrote nothing. Read the captures again and plan from what is there now.
      if (!isGuardMissed(error) || attempt >= REREAD_TRIES) throw error;
      [current, candidates] = await db.batch([owned(), nearby()]).then(([o, n]) => [o, n.map(toCandidate)] as const);
    }
  }
}

async function applyRereads(db: Db, userId: string, ctx: DecisionContext, items: RereadItem[], stored: CaptureRow[], nearby: DuplicateCandidate[]): Promise<RereadResult[]> {
  const byId = new Map(stored.map((c) => [c.id, c]));
  const results: RereadResult[] = items.map((i) => ({ captureId: i.captureId, outcome: "skipped", reason: null, transactionId: null }));
  const writes: unknown[] = [];
  /** Where each queued or duplicate capture's guarded update sits in the batch, to learn whether it applied. */
  const queuedAt = new Map<number, number>();
  const candidates = [...nearby];
  const indexOf = new Map(items.map((i, n) => [i.captureId, n]));
  /** Captures discarded in this batch as the earlier copy of a booked payment: their own turn (and answer) stands as set. */
  const superseded = new Set<string>();
  const forget = (id: string) => {
    const at = candidates.findIndex((c) => c.id === id);
    if (at >= 0) candidates.splice(at, 1);
  };
  const now = Date.now();
  items.forEach((item, index) => {
    const row = byId.get(item.captureId);
    if (superseded.has(item.captureId)) return;
    if (!row || row.status !== "pending" || row.parserVersion >= item.parserVersion || !isBetterRead(row, item.parse)) return;
    // A field the new read did not find keeps the stored value, so the decision (account match too) sees both.
    const p = mergeRead(row, item.parse);
    const d = decide(ctx, p);
    // Still waiting and not yet re-read by this version or a newer one (a retry, or another request).
    const guard = and(eq(captures.id, row.id), eq(captures.userId, userId), eq(captures.status, "pending"), lt(captures.parserVersion, item.parserVersion));
    const columns = { ...parsedColumns(p, item.parserVersion), accountId: d.accountId, updatedAt: now };
    // Same rule as sync: the same payment kept from the other channel is booked once. The better read wins: a twin
    // still waiting in Review while this read would be booked by itself is the one discarded.
    const twin = findCrossChannelDuplicate(candidates, { channel: row.channel, receivedAt: row.receivedAt, parse: p });
    if (twin && !(d.create && !twin.transactionId)) {
      queuedAt.set(index, writes.length);
      writes.push(
        db.update(captures).set({ ...columns, accountId: null, reason: null, transactionId: twin.transactionId, status: "discarded" }).where(guard).returning({ id: captures.id }),
      );
      results[index] = { captureId: item.captureId, outcome: "duplicate", reason: null, transactionId: twin.transactionId };
      forget(row.id);
      return;
    }
    if (d.create) {
      const transactionId = newId();
      // The capture's UPDATE holds the check; GUARD_MISSED fails the whole batch when it matched nothing, so the
      // transaction is never made for a capture resolved or discarded since the read.
      writes.push(
        db.update(captures).set({ ...columns, reason: null, transactionId, status: "resolved" }).where(guard),
        db.run(GUARD_MISSED),
        db.insert(transactions).values(transactionRow(userId, transactionId, row, p, d)),
      );
      results[index] = { captureId: item.captureId, outcome: "created", reason: null, transactionId };
      if (twin) {
        // The earlier waiting copy becomes the duplicate, pointing at the booked payment (it may be an item of this batch).
        writes.push(
          db
            .update(captures)
            .set({ status: "discarded", reason: null, accountId: null, transactionId, updatedAt: now })
            .where(and(eq(captures.id, twin.id), eq(captures.userId, userId), eq(captures.status, "pending"))),
        );
        const twinIndex = indexOf.get(twin.id);
        if (twinIndex !== undefined) results[twinIndex] = { captureId: twin.id, outcome: "duplicate", reason: null, transactionId };
        superseded.add(twin.id);
        forget(twin.id);
      }
      forget(row.id);
      candidates.push({ id: row.id, channel: row.channel, receivedAt: row.receivedAt, type: p.type, amount: p.amount, last4: p.last4, merchant: p.merchant, ref: p.ref, transactionId });
    } else {
      queuedAt.set(index, writes.length);
      writes.push(db.update(captures).set({ ...columns, reason: d.reason }).where(guard).returning({ id: captures.id }));
      results[index] = { captureId: item.captureId, outcome: "queued", reason: d.reason, transactionId: null };
      const at = candidates.findIndex((c) => c.id === row.id);
      const updated = { id: row.id, channel: row.channel, receivedAt: row.receivedAt, type: p.type, amount: p.amount, last4: p.last4, merchant: p.merchant, ref: p.ref, transactionId: null };
      if (at >= 0) candidates[at] = updated;
      else candidates.push(updated);
    }
  });
  if (!writes.length) return results;
  const done = (await db.batch(writes as unknown as Parameters<typeof db.batch>[0])) as readonly unknown[];
  // A queued update that matched nothing changed since the read: nothing was written for it.
  for (const [index, at] of queuedAt) {
    if (!(done[at] as unknown[]).length) results[index] = { captureId: items[index]!.captureId, outcome: "skipped", reason: null, transactionId: null };
  }
  return results;
}
