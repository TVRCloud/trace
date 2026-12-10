import type { D1Database } from "@cloudflare/workers-types";
import { recurringSeries } from "@trace/db";
import { addDays } from "@trace/shared/accounts";
import { todayIn } from "@trace/shared/overview";
import { MAX_CATCH_UP, RECURRING_BLOCKED, dueAt } from "@trace/shared/recurring";
import { type SQL, and, inArray, isNull, sql } from "drizzle-orm";
import { createDb } from "../../lib/db";
import { log } from "../../lib/telemetry/log";
import { type Row, moveOn, occurrenceInsert } from "./recurring.service";

// The recurring cron (ADR 0029): posts what is due for series set to add themselves. Runs from jobs/index.ts.

/** How many series one cron run reads. */
export const CRON_SERIES_LIMIT = 25;
/**
 * D1 queries one cron run may send, reads included. D1 Free allows 50 queries per Worker invocation, and a
 * `db.batch()` counts as one (developers.cloudflare.com/d1/platform/limits); the rest is headroom. Each series is one
 * batch, so with CRON_SERIES_LIMIT a run sends at most 2 + 25 + 3 = 30. A series that does not fit waits for the next
 * run (30 minutes).
 */
export const CRON_QUERY_BUDGET = 40;
/** Distinct time zones the due check spells out; series in other zones wait until they are due everywhere (at most a day). */
export const CRON_ZONES_MAX = 40;

type DueRow = Row & { timezone: string; accountOk: number; categoryOk: number };

/**
 * Cron: post what is due for series set to post by themselves (ADR 0029). The queue is the partial index
 * recurring_auto_due_idx, read in (next_due, id) order. "Due" is judged in each owner's time zone inside the query:
 * a date up to yesterday (UTC) is due in every zone; for today and tomorrow the query compares with each zone's own
 * day (one small read finds the zones), so a series that is not due yet is never read and never touched.
 *
 * A series whose account was deleted or archived, or whose category was deleted, is marked blocked and leaves the
 * queue until it is edited, posted by a tap, or its account is restored; a series whose post fails is marked
 * blocked too, so it cannot fail every run. Up to MAX_CATCH_UP occurrences per series per run, oldest first, and
 * never more than CRON_QUERY_BUDGET D1 queries in all; the rest waits for the next run.
 */
export async function postDueSeries(
  d1: D1Database,
  now = new Date(),
): Promise<{ series: number; posted: number; failed: number; blocked: number; queries: number }> {
  const db = createDb(d1);
  const utcToday = now.toISOString().slice(0, 10);
  // No zone is more than a day behind or ahead of UTC (UTC-12 to UTC+14).
  const dueEverywhere = addDays(utcToday, -1);
  const horizon = addDays(utcToday, 1);
  const queue = sql`r.auto_post = 1 and r.paused_at is null and r.deleted_at is null and r.blocked_reason is null and r.next_due is not null`;
  let queries = 0;

  const zones = await db.all<{ timezone: string }>(sql`
    select distinct s.timezone as timezone
      from recurring_series r join user_settings s on s.user_id = r.user_id
     where ${queue} and r.next_due > ${dueEverywhere} and r.next_due <= ${horizon}
     limit ${CRON_ZONES_MAX}`);
  queries++;
  const cases: SQL[] = [];
  for (const { timezone } of zones) {
    try {
      cases.push(sql`when ${timezone} then ${todayIn(timezone, now)}`);
    } catch {
      // A zone this runtime cannot read: its series wait until due everywhere, then fail below and are blocked.
    }
  }
  const dueBy = cases.length ? sql`(case s.timezone ${sql.join(cases, sql` `)} else ${dueEverywhere} end)` : sql`${dueEverywhere}`;
  const live = (column: SQL) =>
    sql`exists (select 1 from accounts a where a.id = ${column} and a.user_id = r.user_id and a.deleted_at is null and a.archived_at is null)`;
  const rows = await db.all<DueRow>(sql`
    select r.*, s.timezone as timezone,
           (${live(sql`r.account_id`)} and (r.to_account_id is null or ${live(sql`r.to_account_id`)})) as accountOk,
           (r.category_id is null or exists (select 1 from categories c where c.id = r.category_id and c.user_id = r.user_id and c.deleted_at is null)) as categoryOk
      from recurring_series r join user_settings s on s.user_id = r.user_id
     where ${queue} and r.next_due <= ${horizon} and r.next_due <= ${dueBy}
     order by r.next_due, r.id
     limit ${CRON_SERIES_LIMIT}`);
  queries++;

  const blockedIds = { account: [] as string[], category: [] as string[], failed: [] as string[] };
  let posted = 0;
  let touched = 0;
  let failed = 0;
  // Room kept for the blocked updates (one query per reason) at the end.
  const room = () => CRON_QUERY_BUDGET - queries - 3;
  for (const raw of rows) {
    const row = toRow(raw);
    if (!raw.accountOk) {
      blockedIds.account.push(row.id);
      continue;
    }
    if (!raw.categoryOk) {
      blockedIds.category.push(row.id);
      continue;
    }
    if (room() < 1) break;
    const inserts = [];
    let next = row;
    try {
      // Inside the guard: a stored time zone this runtime cannot read must not stop the other people's series.
      const today = todayIn(raw.timezone, now);
      while (next.nextDue !== null && next.nextDue <= today && inserts.length < MAX_CATCH_UP) {
        inserts.push(occurrenceInsert(db, row, next.nextDue, today));
        const after = next.nextIndex + 1;
        next = { ...next, nextIndex: after, nextDue: dueAt(row, row.endDate, after) };
      }
    } catch (error) {
      failed++;
      blockedIds.failed.push(row.id);
      log("error", "recurring.post_failed", { series: row.id, error });
      continue;
    }
    // Not due in the owner's own day after all (the clock moved between the reads): leave it untouched.
    if (!inserts.length) continue;
    try {
      queries++;
      await db.batch([...inserts, moveOn(db, row, next.nextIndex)] as unknown as Parameters<typeof db.batch>[0]);
      touched++;
      posted += inserts.length;
    } catch (error) {
      // All or nothing: nothing was half-posted. Blocked, so a series that always fails cannot use every run's room.
      failed++;
      blockedIds.failed.push(row.id);
      log("error", "recurring.post_failed", { series: row.id, error });
    }
  }

  let blocked = 0;
  for (const reason of RECURRING_BLOCKED) {
    const ids = blockedIds[reason];
    if (!ids.length) continue;
    queries++;
    await db
      .update(recurringSeries)
      .set({ blockedReason: reason })
      .where(and(inArray(recurringSeries.id, ids), isNull(recurringSeries.blockedReason)))
      .catch((error: unknown) => log("error", "recurring.block_failed", { reason, error }));
    blocked += ids.length;
    log("warn", "recurring.blocked", { reason, count: ids.length });
  }
  return { series: touched, posted, failed, blocked, queries };
}

/** The raw SQL row has the column names the table has; map the snake_case ones the join returns. */
function toRow(r: Record<string, unknown>): Row {
  const x = r as Record<string, unknown>;
  return {
    id: x.id as string,
    userId: x.user_id as string,
    type: x.type as Row["type"],
    amount: x.amount as number,
    accountId: x.account_id as string,
    toAccountId: (x.to_account_id as string | null) ?? null,
    categoryId: (x.category_id as string | null) ?? null,
    payee: (x.payee as string | null) ?? null,
    note: (x.note as string | null) ?? null,
    every: x.every as number,
    unit: x.unit as Row["unit"],
    startDate: x.start_date as string,
    endDate: (x.end_date as string | null) ?? null,
    nextIndex: x.next_index as number,
    nextDue: (x.next_due as string | null) ?? null,
    autoPost: Boolean(x.auto_post),
    pausedAt: (x.paused_at as number | null) ?? null,
    blockedReason: (x.blocked_reason as Row["blockedReason"]) ?? null,
    createdAt: x.created_at as number,
    updatedAt: x.updated_at as number,
    deletedAt: (x.deleted_at as number | null) ?? null,
  };
}
