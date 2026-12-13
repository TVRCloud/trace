import type { D1Database, D1PreparedStatement } from "@cloudflare/workers-types";
import { addDays } from "@trace/shared/accounts";
import { newId } from "@trace/shared/id";
import { budgetLevel } from "@trace/shared/budgets";
import { addMonths } from "@trace/shared/dates";
import {
  NOTIFICATION_KEEP_DAYS,
  NOTIFICATION_LINKS,
  NOTIFY_HOUR,
  type NotificationKind,
  billCopy,
  billKey,
  budgetCopy,
  budgetKey,
  localClock,
  recapCopy,
  recapKey,
  reviewCopy,
  reviewKey,
} from "@trace/shared/notifications";
import { log } from "../../lib/telemetry/log";
import {
  type BillCandidate,
  type BudgetCandidate,
  type RecapCandidate,
  type ReviewCandidate,
  type Zones,
  BUDGET_ACTIVE_MS,
  candidateStatements,
} from "./notifications.candidates";

// The notifications cron (ADR 0038, release 1: the inbox). Runs from jobs/index.ts on its own expression
// (`15,45 * * * *`), so it has its own 10 ms CPU and 50-query budget apart from the recurring run. Per run: one read of
// the time zones in use, one batch of reads (what is due, in each owner's own day), and the inserts in batches of
// INSERT_CHUNK. Rows are INSERT OR IGNORE on the unique (user_id, dedupe_key) index, so a repeat or an overlapping run
// makes nothing twice. Quiet hours do not apply: they delay a push, and the inbox has none.

/** The cron expression this job runs on (wrangler.jsonc `triggers.crons`). */
export const NOTIFY_CRON = "15,45 * * * *";
/** Time zones read per run, the ones with most people first; a person in any other zone waits (a log line says so). */
export const NOTIFY_ZONES_MAX = 40;
/** Statements per D1 batch for the inserts. */
export const INSERT_CHUNK = 50;
/**
 * D1 queries one run may send: 1 zones + 1 reads + inserts (at most 200 rows and as many prunes, in chunks). D1 Free
 * allows 50 per invocation; the worst case here is 1 + 1 + 8 = 10.
 */
export const NOTIFY_QUERY_BUDGET = 40;

const INSERT = `insert or ignore into notifications (id, user_id, kind, dedupe_key, title, body, link, data, created_at) values (?, ?, ?, ?, ?, ?, ?, ?, ?)`;
const DAY_MS = 86_400_000;

type NewRow = { userId: string; kind: NotificationKind; dedupeKey: string; title: string; body: string; data: Record<string, unknown> };
export type NotifyResult = { zones: number; candidates: number; queries: number; created: number };

/** Zone facts for each query; a zone the runtime cannot read is left out (its people get nothing until it is fixed). */
function zoneFacts(timezones: readonly string[], now: Date): Zones {
  const zones: Zones = { bills: [], budgets: [], review: [], recap: [] };
  for (const tz of timezones) {
    try {
      const c = localClock(tz, now);
      if (c.hour >= NOTIFY_HOUR.bill) zones.bills.push([tz, c.date, addDays(c.date, 1)]);
      zones.budgets.push([tz, c.date.slice(0, 7), addMonths(c.date.slice(0, 7), -1), c.date]);
      if (c.hour >= NOTIFY_HOUR.review) zones.review.push([tz, c.date]);
      // The first day of a person's week (their own week start, checked in SQL): about the week that just ended.
      if (c.hour >= NOTIFY_HOUR.recap) {
        const from = addDays(c.date, -7);
        zones.recap.push([tz, from, addDays(c.date, -1), addDays(from, -7), addDays(from, -1), c.weekday]);
      }
    } catch {
      log("warn", "notifications.zone_unreadable", {});
    }
  }
  return zones;
}

function billRow(b: BillCandidate): NewRow {
  return {
    userId: b.userId,
    kind: "bill_due",
    dedupeKey: billKey(b.seriesId, b.dueDate, b.whenDue),
    ...billCopy(b.name, b.whenDue),
    data: { seriesId: b.seriesId, dueDate: b.dueDate, when: b.whenDue, amount: b.amount },
  };
}

/** One row at most per budget: over when spent passes the limit, near once spent reaches its warning percent. Same rule as the Plan screen. */
function budgetRow(b: BudgetCandidate): NewRow | null {
  const level = budgetLevel({ spent: b.spent, limit: b.limit, alertPercent: b.alertPercent, active: true });
  if (level !== "near" && level !== "over") return null;
  if (level === "over" ? !b.overOn : !b.nearOn || b.hasNear) return null;
  const percent = Math.floor((b.spent * 100) / b.limit);
  return {
    userId: b.userId,
    kind: level === "over" ? "budget_over" : "budget_near",
    dedupeKey: budgetKey(b.budgetId, b.month, level),
    ...budgetCopy(b.name, level, percent, b.today),
    data: { budgetId: b.budgetId, categoryId: b.categoryId, month: b.month, spent: b.spent, limit: b.limit, percent },
  };
}

const reviewRow = (r: ReviewCandidate): NewRow => ({
  userId: r.userId,
  kind: "review_digest",
  dedupeKey: reviewKey(r.today),
  ...reviewCopy(r.n),
  data: { count: r.n, date: r.today },
});

const recapRow = (r: RecapCandidate): NewRow => ({
  userId: r.userId,
  kind: "weekly_recap",
  dedupeKey: recapKey(r.from),
  ...recapCopy(r.spent, r.previousSpent),
  data: { from: r.from, to: r.to, spent: r.spent, previousSpent: r.previousSpent },
});

/**
 * Makes the inbox rows that are due now. Reads never write: only the final batches do. Returns what it did, with the
 * number of D1 queries it sent (never more than NOTIFY_QUERY_BUDGET).
 */
export async function createNotifications(d1: D1Database, now = new Date()): Promise<NotifyResult> {
  let queries = 0;
  const { results: zoneList } = await d1
    .prepare("select timezone from user_settings group by timezone order by count(*) desc, timezone limit ?1")
    .bind(NOTIFY_ZONES_MAX + 1)
    .all<{ timezone: string }>();
  queries++;
  if (zoneList.length > NOTIFY_ZONES_MAX) log("warn", "notifications.zones_capped", { max: NOTIFY_ZONES_MAX });
  const zones = zoneFacts(zoneList.slice(0, NOTIFY_ZONES_MAX).map((z) => z.timezone), now);

  const utc = now.toISOString().slice(0, 10);
  const statements = candidateStatements(d1, zones, { yesterday: addDays(utc, -1), dayAfterTomorrow: addDays(utc, 2), activeSince: now.getTime() - BUDGET_ACTIVE_MS });
  if (!statements.length) return { zones: zoneList.length, candidates: 0, queries, created: 0 };
  const results = await d1.batch(statements.map((s) => s.statement));
  queries++;

  const rows: NewRow[] = [];
  statements.forEach(({ kind }, i) => {
    const found = results[i]?.results ?? [];
    if (kind === "bills") rows.push(...(found as BillCandidate[]).map(billRow));
    else if (kind === "budgets") for (const b of found as BudgetCandidate[]) {
      const row = budgetRow(b);
      if (row) rows.push(row);
    }
    else if (kind === "review") rows.push(...(found as ReviewCandidate[]).map(reviewRow));
    else rows.push(...(found as RecapCandidate[]).map(recapRow));
  });
  if (!rows.length) return { zones: zoneList.length, candidates: 0, queries, created: 0 };

  const createdAt = now.getTime();
  const writes: D1PreparedStatement[] = rows.map((r) =>
    d1
      .prepare(INSERT)
      .bind(newId(), r.userId, r.kind, r.dedupeKey, r.title, r.body, NOTIFICATION_LINKS[r.kind], JSON.stringify(r.data), createdAt),
  );
  // Prune the people who just got a row: their rows older than the keep window, by the (user_id, created_at) index.
  const cutoff = createdAt - NOTIFICATION_KEEP_DAYS * DAY_MS;
  for (const userId of new Set(rows.map((r) => r.userId))) {
    writes.push(d1.prepare("delete from notifications where user_id = ?1 and created_at < ?2").bind(userId, cutoff));
  }
  let created = 0;
  for (let i = 0; i < writes.length && queries < NOTIFY_QUERY_BUDGET; i += INSERT_CHUNK) {
    const done = await d1.batch(writes.slice(i, i + INSERT_CHUNK));
    queries++;
    // Only the insert statements count; a row the unique index ignored changed nothing.
    created += done.reduce((n, r, j) => n + (i + j < rows.length ? (r.meta.changes ?? 0) : 0), 0);
  }
  return { zones: zoneList.length, candidates: rows.length, queries, created };
}
