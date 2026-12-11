import type { D1Database } from "@cloudflare/workers-types";
import { captureFormats, captures, transactions } from "@trace/db";
import { type Capture, type CaptureItem, type CaptureReason, type RereadItem, type RereadResult, type SyncResult } from "@trace/shared/captures";
import { newId } from "@trace/shared/id";
import { and, eq, inArray, lt, sql } from "drizzle-orm";
import { createDb } from "../../lib/db";
import { GUARD_MISSED, isGuardMissed } from "../../lib/saves";
import { log } from "../../lib/telemetry/log";
import { FORMATS_PER_REQUEST, FORMAT_ROWS_MAX, formatId, sanitizeFormat, sanitizeSender } from "./capture-format";
import { type Db, type DecisionContext, decide, decisionContext, decisionReads, mergeRead, parsedColumns, transactionRow } from "./capture-decision";
import { isBetterRead, uniqueByHash } from "./captures.utils";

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

export async function syncCaptures(d1: D1Database, userId: string, items: CaptureItem[]): Promise<SyncResult[]> {
  const unique = uniqueByHash(items);
  const db = createDb(d1);
  const [seenByHash, seenById, ...rows] = await db.batch([
    db.select().from(captures).where(and(eq(captures.userId, userId), inArray(captures.contentHash, unique.map((i) => i.contentHash)))),
    db.select().from(captures).where(inArray(captures.id, items.map((i) => i.id))),
    ...decisionReads(db, userId),
  ]);
  const ctx = decisionContext(rows);
  const byHash = new Map(seenByHash.map((c) => [c.contentHash, c]));
  const byId = new Map(seenById.filter((c) => c.userId === userId).map((c) => [c.id, c]));
  // An id that already belongs to someone else is refused, never reused.
  const foreign = new Set(seenById.filter((c) => c.userId !== userId).map((c) => c.id));
  const results = new Map<string, SyncResult>();
  const unmatched: { item: CaptureItem; reason: CaptureReason }[] = [];
  const captureRows: (typeof captures.$inferInsert)[] = [];
  const txRows: (typeof transactions.$inferInsert)[] = [];

  for (const item of items) {
    if (foreign.has(item.id)) {
      results.set(item.id, { id: item.id, outcome: "rejected", reason: null, transactionId: null });
      continue;
    }
    // A retry of something already stored: answer as before.
    const known = byId.get(item.id);
    if (known) {
      results.set(item.id, { id: item.id, outcome: known.transactionId ? "created" : "queued", reason: known.reason ?? null, transactionId: known.transactionId ?? null });
      continue;
    }
    const dupe = byHash.get(item.contentHash);
    if (dupe || !unique.includes(item)) {
      results.set(item.id, { id: item.id, outcome: "duplicate", reason: null, transactionId: dupe?.transactionId ?? null });
      continue;
    }
    const p = item.parse;
    const d = decide(ctx, p);
    const transactionId = d.create ? newId() : null;
    if (transactionId) txRows.push(transactionRow(userId, transactionId, item, p, d));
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
    if (!d.create) unmatched.push({ item, reason: d.reason });
    results.set(item.id, { id: item.id, outcome: d.create ? "created" : "queued", reason: d.create ? null : d.reason, transactionId });
  }

  const writes = [
    // No "on conflict do nothing": a clash (two syncs racing) fails the whole
    // batch, which D1 runs as one transaction, and the phone simply retries.
    // One insert per capture: a multi-row insert of 50 captures would pass D1's 100 bound values per statement.
    ...captureRows.map((c) => db.insert(captures).values(c)),
    ...txRows.map((t) => db.insert(transactions).values(t)),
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
  const [stored, ...rows] = await db.batch([owned(), ...decisionReads(db, userId)]);
  const ctx = decisionContext(rows);
  let current = stored;
  for (let attempt = 1; ; attempt++) {
    try {
      const results = await applyRereads(db, userId, ctx, items, current);
      const count = (o: RereadResult["outcome"]) => results.filter((r) => r.outcome === o).length;
      log("info", "capture.reread", { items: items.length, created: count("created"), queued: count("queued"), skipped: count("skipped") }, { anonymous: true });
      return results;
    } catch (error) {
      // A capture changed after the read (resolved, discarded or re-read on another request): the batch
      // stopped at its guard and wrote nothing. Read the captures again and plan from what is there now.
      if (!isGuardMissed(error) || attempt >= REREAD_TRIES) throw error;
      current = await owned();
    }
  }
}

async function applyRereads(db: Db, userId: string, ctx: DecisionContext, items: RereadItem[], stored: CaptureRow[]): Promise<RereadResult[]> {
  const byId = new Map(stored.map((c) => [c.id, c]));
  const results: RereadResult[] = items.map((i) => ({ captureId: i.captureId, outcome: "skipped", reason: null, transactionId: null }));
  const writes: unknown[] = [];
  /** Where each queued capture's guarded update sits in the batch, to learn whether it applied. */
  const queuedAt = new Map<number, number>();
  const now = Date.now();
  items.forEach((item, index) => {
    const row = byId.get(item.captureId);
    if (!row || row.status !== "pending" || row.parserVersion >= item.parserVersion || !isBetterRead(row, item.parse)) return;
    // A field the new read did not find keeps the stored value, so the decision (account match too) sees both.
    const p = mergeRead(row, item.parse);
    const d = decide(ctx, p);
    // Still waiting and not yet re-read by this version or a newer one (a retry, or another request).
    const guard = and(eq(captures.id, row.id), eq(captures.userId, userId), eq(captures.status, "pending"), lt(captures.parserVersion, item.parserVersion));
    const columns = { ...parsedColumns(p, item.parserVersion), accountId: d.accountId, updatedAt: now };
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
    } else {
      queuedAt.set(index, writes.length);
      writes.push(db.update(captures).set({ ...columns, reason: d.reason }).where(guard).returning({ id: captures.id }));
      results[index] = { captureId: item.captureId, outcome: "queued", reason: d.reason, transactionId: null };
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

/**
 * The anonymised template of each message that went to Review (ADR 0030): one
 * log line and one counted row in capture_formats, with no user id and no
 * amount. Best effort: the person's captures are already saved, so a failure
 * here is logged and never fails the sync.
 */
async function recordFormats(d1: D1Database, unmatched: { item: CaptureItem; reason: CaptureReason }[]) {
  const seen = new Map<string, typeof captureFormats.$inferInsert & { hits: number }>();
  // Day precision, so a row's times cannot be matched to one person's request in the logs.
  const today = Math.floor(Date.now() / 86_400_000) * 86_400_000;
  // Only a message no parser could read carries an outline (ADR 0030); one that was read as money never does.
  for (const { item, reason } of unmatched.filter((u) => u.item.parse.kind === "unknown").slice(0, FORMATS_PER_REQUEST)) {
    const format = sanitizeFormat(item.format);
    if (!format) continue;
    const sender = sanitizeSender(item.sender, item.packageName);
    const { parserId, parserVersion } = item.parse;
    // The outline itself stays out of the logs (Workers Logs keep more than we need); it is read from capture_formats.
    log("info", "capture.unmatched", { reason, sender, parserId, parserVersion }, { anonymous: true });
    const id = await formatId(sender, format);
    const row = seen.get(id);
    if (row) row.hits += 1;
    else {
      seen.set(id, { id, sender, channel: item.channel, parserId, parserVersion, reason, format, firstSeenAt: today, lastSeenAt: today, hits: 1 });
    }
  }
  if (!seen.size) return;
  try {
    const db = createDb(d1);
    const rows = [...seen.values()];
    // The cap check reads one row: rows are only added, so the largest rowid is at least the row count (a manual
    // delete can only make it stricter). A count(*) here read all 5000 rows on every sync.
    const top = (await db.get<{ n: number | null }>(sql`select max(rowid) as n from ${captureFormats}`))?.n ?? 0;
    // Under the cap: new formats are added. At it: only formats already known are counted.
    const writes = rows.map(({ hits, ...row }) =>
      top < FORMAT_ROWS_MAX
        ? db
            .insert(captureFormats)
            .values({ ...row, count: hits })
            .onConflictDoUpdate({
              target: captureFormats.id,
              set: { count: sql`${captureFormats.count} + ${hits}`, lastSeenAt: row.lastSeenAt, reason: row.reason },
            })
        : db
            .update(captureFormats)
            .set({ count: sql`${captureFormats.count} + ${hits}`, lastSeenAt: row.lastSeenAt, reason: row.reason })
            .where(eq(captureFormats.id, row.id)),
    );
    const [head, ...tail] = writes;
    if (head) await db.batch([head, ...tail]);
  } catch (error) {
    log("warn", "capture.format_failed", { error: error instanceof Error ? error.message : "unknown" });
  }
}
