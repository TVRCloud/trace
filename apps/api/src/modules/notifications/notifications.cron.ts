import type { D1Database, D1PreparedStatement } from "@cloudflare/workers-types";
import { addDays } from "@trace/shared/accounts";
import { newId } from "@trace/shared/id";
import { budgetLevel } from "@trace/shared/budgets";
import { addMonths } from "@trace/shared/dates";
import {
  NOTIFICATION_KEEP_DAYS,
  NOTIFICATION_KEEP_UNREAD_DAYS,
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
  safeBillName,
  weeklyRecapLink,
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
// makes nothing twice. Quiet hours do not apply here: they delay a push (notifications.push.ts), and the inbox has none. A new row is `pending` for the sender, due now.

/** The cron expression this job runs on (wrangler.jsonc `triggers.crons`). */
export const NOTIFY_CRON = "15,45 * * * *";
/** Time zones looked at per kind and run. A longer list is served in turns (see pickZones), so every zone gets its run. */
export const NOTIFY_ZONES_MAX = 40;
/** Statements per D1 batch for the inserts. */
export const INSERT_CHUNK = 50;
/** Rows of the inbox table the prune looks at per run: the table is swept in windows of this size, one window a run. */
export const PRUNE_ROWS = 400;
/**
 * D1 queries one run may send: 1 zones + 4 reads + inserts (at most 200 rows, in chunks of 50) + 1 prune. D1 Free
 * allows 50 per invocation; the worst case here is 1 + 4 + 8 + 1 = 14.
 */
export const NOTIFY_QUERY_BUDGET = 40;
/** The most D1 queries the create step can send: 1 zones + 4 reads + 8 insert chunks + 1 prune. The send step budgets with it when the create step throws. */
export const NOTIFY_WORST_QUERIES = 14;
const SLOT_MS = 30 * 60 * 1000;
/** Push devices unseen this long are removed. */
export const ENDPOINT_KEEP_DAYS = 30;

// A row is `pending` only when its person has a device whose session is still valid; otherwise it is born `skipped`, so a person
// with no phone never uses a read slot of the sender's queue (notifications.push.ts).
const INSERT = `insert or ignore into notifications (id, user_id, kind, dedupe_key, title, body, link, data, created_at, deliver_after, push_state)
  select ?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?9,
         case when exists (select 1 from push_endpoints e join session s on s.id = e.session_id where e.user_id = ?2 and e.kind = 'fcm' and s.expires_at > ?9) then 'pending' else 'skipped' end`;
const DAY_MS = 86_400_000;

type NewRow = { userId: string; kind: NotificationKind; dedupeKey: string; title: string; body: string; data: Record<string, unknown>; link?: string };
export type NotifyResult = { zones: number; candidates: number; queries: number; created: number };

/**
 * At most NOTIFY_ZONES_MAX of a list, starting where the last run stopped: the start moves by that many every 30 minutes
 * (the run's slot), so with Z zones every one is served within ceil(Z / max) + 1 consecutive runs, with no stored cursor.
 */
export function pickZones<T>(list: readonly T[], slot: number): T[] {
  if (list.length <= NOTIFY_ZONES_MAX) return [...list];
  const start = (slot * NOTIFY_ZONES_MAX) % list.length;
  return Array.from({ length: NOTIFY_ZONES_MAX }, (_, i) => list[(start + i) % list.length] as T);
}

/**
 * Zone facts for each query. Bills, the digest and the recap only list zones whose local hour is inside their window
 * (so a run reads only people in those zones); each list is cut to NOTIFY_ZONES_MAX in rotation. A zone the runtime
 * cannot read is left out (its people get nothing until it is fixed).
 */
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
  const slot = Math.floor(now.getTime() / SLOT_MS);
  const cut = { bills: pickZones(zones.bills, slot), budgets: pickZones(zones.budgets, slot), review: pickZones(zones.review, slot), recap: pickZones(zones.recap, slot) };
  if (Object.values(zones).some((z) => z.length > NOTIFY_ZONES_MAX)) log("warn", "notifications.zones_rotated", { max: NOTIFY_ZONES_MAX });
  return cut;
}

/** First of payee, note, category, account that has something left once amounts are cleaned out; "A bill" otherwise. */
const billName = (b: BillCandidate) => [b.payee, b.note, b.category, b.account].map(safeBillName).find(Boolean) ?? "A bill";

function billRow(b: BillCandidate): NewRow {
  return {
    userId: b.userId,
    kind: "bill_due",
    dedupeKey: billKey(b.seriesId, b.dueDate, b.whenDue),
    ...billCopy(billName(b), b.whenDue),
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
  link: weeklyRecapLink(r.from),
  ...recapCopy(r.spent, r.previousSpent),
  data: { from: r.from, to: r.to, spent: r.spent, previousSpent: r.previousSpent },
});

const UNREAD_FLAG = "read_at is null and deleted_at is null";

/**
 * Removes old rows from one window of the table (by rowid, which grows with time): read or deleted rows older than
 * NOTIFICATION_KEEP_DAYS and unread rows older than NOTIFICATION_KEEP_UNREAD_DAYS. The window moves each run (slot),
 * so the whole table is swept in turns whoever got a new row, and a run reads at most PRUNE_ROWS rows.
 */
function pruneStatement(d1: D1Database, now: number): D1PreparedStatement {
  return d1
    .prepare(
      `with w(c) as (select (cast(?1 as integer) % ((select coalesce(max(rowid), 0) from notifications) / cast(?2 as integer) + 1)) * cast(?2 as integer))
       delete from notifications
        where rowid >= (select c from w) and rowid < (select c from w) + cast(?2 as integer)
          and ((not (${UNREAD_FLAG}) and created_at < ?3) or created_at < ?4)`,
    )
    .bind(Math.floor(now / SLOT_MS), PRUNE_ROWS, now - NOTIFICATION_KEEP_DAYS * DAY_MS, now - NOTIFICATION_KEEP_UNREAD_DAYS * DAY_MS);
}

/** Devices not seen for ENDPOINT_KEEP_DAYS (the app re-registers on each start): their token is likely dead. Uses the last_seen_at index. */
const pruneEndpoints = (d1: D1Database, now: number): D1PreparedStatement =>
  d1.prepare("delete from push_endpoints where last_seen_at < ?").bind(now - ENDPOINT_KEEP_DAYS * DAY_MS);

/**
 * Makes the inbox rows that are due now. Reads never write: only the inserts and the prune do. Each kind is read and
 * written on its own, so one that fails (logged) does not drop the others. Returns what it did, with the number of D1
 * queries it sent (never more than NOTIFY_QUERY_BUDGET).
 */
export async function createNotifications(d1: D1Database, now = new Date()): Promise<NotifyResult> {
  let queries = 0;
  const result: NotifyResult = { zones: 0, candidates: 0, queries: 0, created: 0 };
  try {
    const { results: zoneList } = await d1.prepare("select timezone from user_settings group by timezone order by timezone limit 1000").all<{ timezone: string }>();
    queries++;
    result.zones = zoneList.length;
    const zones = zoneFacts(zoneList.map((z) => z.timezone), now);
    const utc = now.toISOString().slice(0, 10);
    const statements = candidateStatements(d1, zones, { yesterday: addDays(utc, -1), dayAfterTomorrow: addDays(utc, 2), activeSince: now.getTime() - BUDGET_ACTIVE_MS });
    const createdAt = now.getTime();
    for (const { kind, statement } of statements) {
      try {
        const { results: found } = await statement.all();
        queries++;
        const rows: NewRow[] = [];
        if (kind === "bills") rows.push(...(found as BillCandidate[]).map(billRow));
        else if (kind === "budgets") {
          for (const b of found as BudgetCandidate[]) {
            const row = budgetRow(b);
            if (row) rows.push(row);
          }
        } else if (kind === "review") rows.push(...(found as ReviewCandidate[]).map(reviewRow));
        else rows.push(...(found as RecapCandidate[]).map(recapRow));
        result.candidates += rows.length;
        const writes = rows.map((r) =>
          d1.prepare(INSERT).bind(newId(), r.userId, r.kind, r.dedupeKey, r.title, r.body, r.link ?? NOTIFICATION_LINKS[r.kind], JSON.stringify(r.data), createdAt),
        );
        for (let i = 0; i < writes.length && queries < NOTIFY_QUERY_BUDGET; i += INSERT_CHUNK) {
          const done = await d1.batch(writes.slice(i, i + INSERT_CHUNK));
          queries++;
          // A row the unique index ignored changed nothing.
          result.created += done.reduce((n, r) => n + (r.meta.changes ?? 0), 0);
        }
      } catch (error) {
        log("error", "notifications.kind_failed", { kind, error: error instanceof Error ? error.message : String(error) });
      }
    }
    try {
      await d1.batch([pruneStatement(d1, createdAt), pruneEndpoints(d1, createdAt)]);
      queries++;
    } catch (error) {
      log("error", "notifications.prune_failed", { error: error instanceof Error ? error.message : String(error) });
    }
  } finally {
    result.queries = queries;
  }
  return result;
}
