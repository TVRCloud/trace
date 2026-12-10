import type { D1Database } from "@cloudflare/workers-types";
import { accountCards, accountMatchDigits, accounts, captureFormats, captures, categories, categoryRules, transactions } from "@trace/db";
import { type Capture, type CaptureItem, type CaptureReason, type SyncResult, captureDecision } from "@trace/shared/captures";
import { newId } from "@trace/shared/id";
import { and, eq, inArray, isNull, sql } from "drizzle-orm";
import { createDb } from "../../lib/db";
import { log } from "../../lib/telemetry/log";
import { FORMATS_PER_REQUEST, FORMAT_ROWS_MAX, formatId, sanitizeFormat, sanitizeSender } from "./capture-format";
import { matchAccount, matchRule, uniqueByHash } from "./captures.utils";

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
  };
}

/** Everything ingest needs about you, in one round trip. */
async function context(d1: D1Database, userId: string, hashes: string[], ids: string[]) {
  const db = createDb(d1);
  const [seenByHash, seenById, live, digits, cards, rules, cats] = await db.batch([
    db.select().from(captures).where(and(eq(captures.userId, userId), inArray(captures.contentHash, hashes))),
    db.select().from(captures).where(inArray(captures.id, ids)),
    db
      .select({ id: accounts.id, type: accounts.type })
      .from(accounts)
      .where(and(eq(accounts.userId, userId), isNull(accounts.deletedAt), isNull(accounts.archivedAt))),
    db.select().from(accountMatchDigits).where(eq(accountMatchDigits.userId, userId)),
    db.select({ accountId: accountCards.accountId, lastFour: accountCards.lastFour }).from(accountCards).where(eq(accountCards.userId, userId)),
    db.select({ match: categoryRules.match, categoryId: categoryRules.categoryId }).from(categoryRules).where(eq(categoryRules.userId, userId)),
    db
      .select({ id: categories.id, kind: categories.kind, name: categories.name })
      .from(categories)
      .where(and(eq(categories.userId, userId), isNull(categories.deletedAt), isNull(categories.archivedAt))),
  ]);
  const withDigits = live.map((a) => ({
    ...a,
    digits: [...digits.filter((d) => d.accountId === a.id).map((d) => d.digits), ...cards.filter((c) => c.accountId === a.id && c.lastFour).map((c) => c.lastFour!)],
  }));
  const fallback = (kind: "expense" | "income") =>
    cats.find((c) => c.kind === kind && c.name === (kind === "expense" ? "Other" : "Other income"))?.id ?? cats.find((c) => c.kind === kind)?.id ?? null;
  return { seenByHash, seenById, accounts: withDigits, rules, fallback, cashAccounts: live.filter((a) => a.type === "cash") };
}

export async function syncCaptures(d1: D1Database, userId: string, items: CaptureItem[]): Promise<SyncResult[]> {
  const unique = uniqueByHash(items);
  const ctx = await context(d1, userId, unique.map((i) => i.contentHash), items.map((i) => i.id));
  const byHash = new Map(ctx.seenByHash.map((c) => [c.contentHash, c]));
  const byId = new Map(ctx.seenById.filter((c) => c.userId === userId).map((c) => [c.id, c]));
  // An id that already belongs to someone else is refused, never reused.
  const foreign = new Set(ctx.seenById.filter((c) => c.userId !== userId).map((c) => c.id));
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
    const decision = captureDecision(p);
    const accountId = matchAccount(ctx.accounts, p.last4);
    // A cash withdrawal moves money to your one cash account (old ingest).
    const cash = p.atm && p.type === "expense" && ctx.cashAccounts.length === 1 && ctx.cashAccounts[0]!.id !== accountId ? ctx.cashAccounts[0]!.id : null;
    const categoryId = cash || !p.type ? null : (matchRule(ctx.rules, p.merchant) ?? ctx.fallback(p.type));
    const create = decision.create && !!accountId && (!!cash || !!categoryId);
    const reason = decision.reason ?? (accountId ? "low_confidence" : "no_matching_account");
    const transactionId = create ? newId() : null;
    if (create && transactionId && accountId && p.type && p.amount) {
      txRows.push({
        id: transactionId,
        userId,
        type: cash ? "transfer" : p.type,
        amount: p.amount,
        accountId,
        toAccountId: cash,
        categoryId,
        occurredAt: p.occurredAt ?? item.receivedAt,
        localDate: item.localDate,
        payee: p.merchant,
        source: item.channel,
        reviewStatus: "unreviewed",
        captureId: item.id,
      });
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
      parserId: p.parserId,
      parserVersion: p.parserVersion,
      confidence: p.confidence,
      type: p.type,
      amount: p.amount,
      currency: p.currency,
      last4: p.last4,
      instrument: p.instrument,
      merchant: p.merchant,
      ref: p.ref,
      bankName: p.bankName,
      balance: p.balance,
      reason: create ? null : reason,
      accountId,
      transactionId,
      status: create ? "resolved" : "pending",
    });
    if (!create) unmatched.push({ item, reason });
    results.set(item.id, { id: item.id, outcome: create ? "created" : "queued", reason: create ? null : reason, transactionId });
  }

  const db = createDb(d1);
  const writes = [
    // No "on conflict do nothing": a clash (two syncs racing) fails the whole
    // batch, which D1 runs as one transaction, and the phone simply retries.
    ...(captureRows.length ? [db.insert(captures).values(captureRows)] : []),
    ...txRows.map((t) => db.insert(transactions).values(t)),
  ];
  const [first, ...rest] = writes;
  if (first) await db.batch([first, ...rest]);
  await recordFormats(d1, unmatched);
  return items.map((i) => results.get(i.id)!);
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
