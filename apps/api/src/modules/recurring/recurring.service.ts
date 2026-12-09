import type { D1Database } from "@cloudflare/workers-types";
import { recurringSeries, transactions } from "@trace/db";
import { newId } from "@trace/shared";
import {
  MAX_CATCH_UP,
  type RecurringSeries,
  type UpdateRecurringInput,
  type createRecurringSchema,
  dueAt,
  firstIndexOnOrAfter,
} from "@trace/shared/recurring";
import { todayIn } from "@trace/shared/overview";
import type { Transaction } from "@trace/shared/transactions";
import { and, asc, eq, isNull, sql } from "drizzle-orm";
import type { z } from "zod";
import { createDb } from "../../lib/db";
import { log } from "../../lib/telemetry/log";
import { getSettings } from "../settings/settings.service";
import { checkRefs, toTransaction } from "../transactions/transactions.service";

// Recurring transactions (issue #41, ADR 0029). A series is a rule; each occurrence
// that gets posted is an ordinary transaction tagged with the series and the
// occurrence date, and a unique index on that pair means posting twice (a retry, a
// second cron run, a tap racing the cron) adds one row.

type Row = typeof recurringSeries.$inferSelect;
type CreateInput = z.output<typeof createRecurringSchema>;
type Issue = { path: string; message: string };

export type RecurringError = { kind: "NOT_FOUND" } | { kind: "ID_TAKEN" } | { kind: "INVALID"; issues: Issue[] } | { kind: "ENDED" };
export type Result<T> = { ok: true; value: T; created?: boolean } | { ok: false; error: RecurringError };

export function toSeries(r: Row): RecurringSeries {
  return {
    id: r.id,
    type: r.type,
    amount: r.amount,
    accountId: r.accountId,
    toAccountId: r.toAccountId ?? null,
    categoryId: r.categoryId ?? null,
    payee: r.payee ?? null,
    note: r.note ?? null,
    every: r.every,
    unit: r.unit,
    startDate: r.startDate,
    endDate: r.endDate ?? null,
    nextDue: r.nextDue ?? null,
    autoPost: r.autoPost,
    paused: r.pausedAt !== null,
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
  };
}

const owned = (userId: string, id: string) => and(eq(recurringSeries.id, id), eq(recurringSeries.userId, userId), isNull(recurringSeries.deletedAt));

async function findRow(d1: D1Database, userId: string, id: string) {
  return createDb(d1).select().from(recurringSeries).where(owned(userId, id)).get();
}

/** Every live series, soonest due first (ended ones last). */
export async function listRecurring(d1: D1Database, userId: string): Promise<RecurringSeries[]> {
  const rows = await createDb(d1)
    .select()
    .from(recurringSeries)
    .where(and(eq(recurringSeries.userId, userId), isNull(recurringSeries.deletedAt)))
    .orderBy(sql`${recurringSeries.nextDue} is null`, asc(recurringSeries.nextDue), asc(recurringSeries.createdAt));
  return rows.map(toSeries);
}

/** The next-occurrence columns for a rule, starting from the first date on or after `from`. */
function schedule(rule: { startDate: string; every: number; unit: Row["unit"]; endDate: string | null }, from: string) {
  const nextIndex = firstIndexOnOrAfter(rule, from);
  return { nextIndex, nextDue: dueAt(rule, rule.endDate, nextIndex) };
}

export async function createRecurring(d1: D1Database, userId: string, input: CreateInput): Promise<Result<RecurringSeries>> {
  const db = createDb(d1);
  const existing = await db.select().from(recurringSeries).where(eq(recurringSeries.id, input.id)).get();
  if (existing) return existing.userId === userId ? { ok: true, value: toSeries(existing) } : { ok: false, error: { kind: "ID_TAKEN" } };
  const issues = await checkRefs(d1, userId, input, true);
  if (issues.length) return { ok: false, error: { kind: "INVALID", issues } };
  const settings = await getSettings(d1, userId);
  // A start in the past begins at the first occurrence from today: it does not post what came before (the person entered that already).
  const next = schedule(input, todayIn(settings.timezone));
  const [row] = await db
    .insert(recurringSeries)
    .values({ ...input, userId, ...next })
    .returning();
  return { ok: true, value: toSeries(row!), created: true };
}

export async function updateRecurring(d1: D1Database, userId: string, id: string, input: UpdateRecurringInput): Promise<Result<RecurringSeries>> {
  const current = await findRow(d1, userId, id);
  if (!current) return { ok: false, error: { kind: "NOT_FOUND" } };
  const { paused, ...fields } = input;
  const merged = { ...current, ...fields };
  const issues = await checkRefs(d1, userId, merged, false);
  if (merged.endDate !== null && merged.endDate < merged.startDate) issues.push({ path: "endDate", message: "The end date is before the start date." });
  if (issues.length) return { ok: false, error: { kind: "INVALID", issues } };
  // A new schedule restarts from the first date on or after today. Resuming from a pause does the same, so a long pause
  // does not turn into a backlog of bills. Changing only the end date keeps where the series is (an overdue bill stays due).
  const resuming = paused === false && current.pausedAt !== null;
  const retimed = ["startDate", "every", "unit"].some((k) => k in fields);
  let next = {};
  if (retimed || resuming) {
    const settings = await getSettings(d1, userId);
    next = schedule(merged, todayIn(settings.timezone));
  } else if ("endDate" in fields) {
    next = { nextDue: dueAt(merged, merged.endDate, current.nextIndex) };
  }
  const [row] = await createDb(d1)
    .update(recurringSeries)
    .set({
      ...fields,
      ...(merged.type === "transfer" ? { categoryId: null } : { toAccountId: null }),
      ...(paused === undefined ? {} : { pausedAt: paused ? (current.pausedAt ?? Date.now()) : null }),
      ...next,
      updatedAt: Date.now(),
    })
    .where(owned(userId, id))
    .returning();
  return { ok: true, value: toSeries(row!) };
}

export async function deleteRecurring(d1: D1Database, userId: string, id: string): Promise<Result<null>> {
  const [row] = await createDb(d1).update(recurringSeries).set({ deletedAt: Date.now(), updatedAt: Date.now() }).where(owned(userId, id)).returning({ id: recurringSeries.id });
  return row ? { ok: true, value: null } : { ok: false, error: { kind: "NOT_FOUND" } };
}

/** Occurrence `row.nextIndex` as an insert, and the series moved on to the occurrence after it. One batch. */
function postStatements(db: ReturnType<typeof createDb>, row: Row, today: string) {
  const date = row.nextDue!;
  const after = row.nextIndex + 1;
  const rule = { startDate: row.startDate, every: row.every, unit: row.unit };
  const localDate = date <= today ? date : today;
  // Noon UTC of the day: only orders rows within the day; the date itself is `local_date`.
  const occurredAt = Date.parse(`${localDate}T12:00:00Z`);
  return [
    db
      .insert(transactions)
      .values({
        id: newId(),
        userId: row.userId,
        type: row.type,
        amount: row.amount,
        accountId: row.accountId,
        toAccountId: row.toAccountId,
        categoryId: row.categoryId,
        occurredAt,
        localDate,
        payee: row.payee,
        note: row.note,
        source: "manual",
        recurringId: row.id,
        recurringDate: date,
      })
      .onConflictDoNothing()
      .returning(),
    db
      .update(recurringSeries)
      .set({ nextIndex: after, nextDue: dueAt(rule, row.endDate, after), updatedAt: Date.now() })
      // The guard makes a second run a no-op: only the run that still sees this occurrence as next moves it on.
      .where(and(eq(recurringSeries.id, row.id), eq(recurringSeries.nextIndex, row.nextIndex))),
  ] as const;
}

/** Add the next occurrence now (the "Add" tap on a due bill). Returns the transaction and the series, moved on. */
export async function postNext(d1: D1Database, userId: string, id: string): Promise<Result<{ transaction: Transaction | null; series: RecurringSeries }>> {
  const row = await findRow(d1, userId, id);
  if (!row) return { ok: false, error: { kind: "NOT_FOUND" } };
  if (row.nextDue === null) return { ok: false, error: { kind: "ENDED" } };
  const issues = await checkRefs(d1, userId, row, false);
  if (issues.length) return { ok: false, error: { kind: "INVALID", issues } };
  const settings = await getSettings(d1, userId);
  const db = createDb(d1);
  const [inserted] = await db.batch(postStatements(db, row, todayIn(settings.timezone)));
  const fresh = await findRow(d1, userId, id);
  return { ok: true, value: { transaction: inserted[0] ? toTransaction(inserted[0]) : null, series: toSeries(fresh!) } };
}

/** Skip the next occurrence: the series moves on without a transaction. */
export async function skipNext(d1: D1Database, userId: string, id: string): Promise<Result<RecurringSeries>> {
  const row = await findRow(d1, userId, id);
  if (!row) return { ok: false, error: { kind: "NOT_FOUND" } };
  if (row.nextDue === null) return { ok: false, error: { kind: "ENDED" } };
  const after = row.nextIndex + 1;
  const [updated] = await createDb(d1)
    .update(recurringSeries)
    .set({ nextIndex: after, nextDue: dueAt(row, row.endDate, after), updatedAt: Date.now() })
    .where(and(owned(userId, id), eq(recurringSeries.nextIndex, row.nextIndex)))
    .returning();
  return { ok: true, value: toSeries(updated ?? (await findRow(d1, userId, id))!) };
}

/** How many series one cron run looks at: keeps a run inside the free plan's CPU limit. */
export const CRON_SERIES_LIMIT = 25;

/**
 * Cron: post what is due for series set to post by themselves. Each person's "today" is in their own time zone,
 * so the read takes everything due by tomorrow (UTC) and each is checked against its owner's local date. Up to
 * Only series whose accounts and category are still live and not archived are read (a bill into a deleted or archived
 * account would put money somewhere the person cannot see); those stay due for a tap. Up to MAX_CATCH_UP occurrences per series per run, oldest first; the rest wait for the next run. A series that fails is
 * logged and skipped; the others still post.
 */
export async function postDueSeries(d1: D1Database, now = new Date()): Promise<{ series: number; posted: number; failed: number }> {
  const db = createDb(d1);
  const horizon = new Date(now.getTime() + 86_400_000).toISOString().slice(0, 10);
  const rows = await db.all<Row & { timezone: string }>(sql`
    select r.*, s.timezone as timezone
      from recurring_series r join user_settings s on s.user_id = r.user_id
     where r.auto_post = 1 and r.paused_at is null and r.deleted_at is null
       and r.next_due is not null and r.next_due <= ${horizon}
       and exists (select 1 from accounts a where a.id = r.account_id and a.user_id = r.user_id and a.deleted_at is null and a.archived_at is null)
       and (r.to_account_id is null or exists (select 1 from accounts a where a.id = r.to_account_id and a.user_id = r.user_id and a.deleted_at is null and a.archived_at is null))
       and (r.category_id is null or exists (select 1 from categories c where c.id = r.category_id and c.user_id = r.user_id and c.deleted_at is null))
     order by r.updated_at limit ${CRON_SERIES_LIMIT}`);
  let posted = 0;
  let touched = 0;
  let failed = 0;
  for (const raw of rows) {
    let n = 0;
    const batch: ReturnType<typeof postStatements>[number][] = [];
    try {
      // Inside the guard: a stored time zone this runtime cannot read must not stop the other people's series.
      const today = todayIn(raw.timezone, now);
      let row = toRow(raw);
      while (row.nextDue !== null && row.nextDue <= today && n < MAX_CATCH_UP) {
        batch.push(...postStatements(db, row, today));
        const after = row.nextIndex + 1;
        row = { ...row, nextIndex: after, nextDue: dueAt(row, row.endDate, after) };
        n++;
      }
    } catch (error) {
      failed++;
      log("error", "recurring.post_failed", { series: raw.id, error });
      await db.update(recurringSeries).set({ updatedAt: Date.now() }).where(eq(recurringSeries.id, raw.id)).catch(() => undefined);
      continue;
    }
    if (n === 0) {
      // Due tomorrow in UTC but not yet in this person's own day: the read cannot tell. Send it to the back of the queue
      // so rows that are not due yet can never use up every run's slots and starve the ones that are.
      await db.update(recurringSeries).set({ updatedAt: Date.now() }).where(eq(recurringSeries.id, raw.id)).catch(() => undefined);
      continue;
    }
    try {
      await db.batch(batch as unknown as [(typeof batch)[number], ...(typeof batch)[number][]]);
      touched++;
      posted += n;
    } catch (error) {
      // One bad series (its account or category was deleted, say) must not stop the others. The batch is all or nothing,
      // so nothing was half-posted; touching `updated_at` sends it to the back of the next run's queue (rows are read
      // oldest-touched first), so a few broken series cannot starve the rest.
      failed++;
      log("error", "recurring.post_failed", { series: raw.id, error });
      await db.update(recurringSeries).set({ updatedAt: Date.now() }).where(eq(recurringSeries.id, raw.id)).catch(() => undefined);
    }
  }
  return { series: touched, posted, failed };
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
    createdAt: x.created_at as number,
    updatedAt: x.updated_at as number,
    deletedAt: (x.deleted_at as number | null) ?? null,
  };
}
