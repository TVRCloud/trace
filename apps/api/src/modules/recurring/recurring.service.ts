import type { D1Database } from "@cloudflare/workers-types";
import { recurringSeries, transactions } from "@trace/db";
import { newId } from "@trace/shared";
import {
  type RecurringSeries,
  type UpdateRecurringInput,
  type createRecurringSchema,
  dueAt,
  firstIndexOnOrAfter,
} from "@trace/shared/recurring";
import { todayIn } from "@trace/shared/overview";
import type { Transaction } from "@trace/shared/transactions";
import { and, asc, eq, isNotNull, isNull, sql } from "drizzle-orm";
import type { z } from "zod";
import { createDb } from "../../lib/db";
import { GUARD_MISSED, alreadyApplied, isGuardMissed, isUniqueError } from "../../lib/saves";
import { getDaySettings } from "../settings/settings.service";
import { checkRefs, toTransaction } from "../transactions/transactions.service";

// Recurring transactions (issue #41, ADR 0029). A series is a rule; each occurrence
// that gets posted is an ordinary transaction tagged with the series and the
// occurrence date, and a unique index on that pair means posting twice (a retry, a
// second cron run, a tap racing the cron) adds one row.

export type Row = typeof recurringSeries.$inferSelect;
type CreateInput = z.output<typeof createRecurringSchema>;
type Issue = { path: string; message: string };

export type RecurringError =
  | { kind: "NOT_FOUND" }
  | { kind: "ID_TAKEN" }
  | { kind: "INVALID"; issues: Issue[] }
  | { kind: "ENDED" }
  | { kind: "CONFLICT"; current: RecurringSeries };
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
    blocked: r.blockedReason ?? null,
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

/** A create whose id is already used: yours comes back (a retry), anyone else's is refused. */
async function existingById(d1: D1Database, userId: string, id: string): Promise<Result<RecurringSeries> | null> {
  const existing = await createDb(d1).select().from(recurringSeries).where(eq(recurringSeries.id, id)).get();
  if (!existing) return null;
  return existing.userId === userId ? { ok: true, value: toSeries(existing) } : { ok: false, error: { kind: "ID_TAKEN" } };
}

export async function createRecurring(d1: D1Database, userId: string, input: CreateInput): Promise<Result<RecurringSeries>> {
  const known = await existingById(d1, userId, input.id);
  if (known) return known;
  const issues = await checkRefs(d1, userId, input, true);
  if (issues.length) return { ok: false, error: { kind: "INVALID", issues } };
  const settings = await getDaySettings(d1, userId);
  // A start in the past begins at the first occurrence from today: it does not post what came before (the person entered that already).
  const next = schedule(input, todayIn(settings.timezone));
  try {
    const [row] = await createDb(d1)
      .insert(recurringSeries)
      .values({ ...input, userId, ...next })
      .returning();
    return { ok: true, value: toSeries(row!), created: true };
  } catch (e) {
    // Two tries of the same save raced past the check above (ADR 0032).
    if (isUniqueError(e)) {
      const raced = await existingById(d1, userId, input.id);
      if (raced) return raced;
    }
    throw e;
  }
}

/** Edits a series. With `base` (the updatedAt it was edited from) a change since is a CONFLICT, checked inside the UPDATE (ADR 0032). */
export async function updateRecurring(
  d1: D1Database,
  userId: string,
  id: string,
  input: UpdateRecurringInput,
  base?: number,
): Promise<Result<RecurringSeries>> {
  const current = await findRow(d1, userId, id);
  if (!current) return { ok: false, error: { kind: "NOT_FOUND" } };
  if (base !== undefined && current.updatedAt !== base) return staleOrSame(current, input);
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
    const settings = await getDaySettings(d1, userId);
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
      // Its accounts and category passed the checks above: the cron may post it by itself again.
      blockedReason: null,
      failCount: 0,
      updatedAt: Date.now(),
    })
    .where(and(owned(userId, id), base === undefined ? undefined : eq(recurringSeries.updatedAt, base)))
    .returning();
  if (row) return { ok: true, value: toSeries(row) };
  const now = await findRow(d1, userId, id);
  return now ? staleOrSame(now, input) : { ok: false, error: { kind: "NOT_FOUND" } };
}

function staleOrSame(row: Row, input: UpdateRecurringInput): Result<RecurringSeries> {
  const current = toSeries(row);
  return alreadyApplied(input, current) ? { ok: true, value: current } : { ok: false, error: { kind: "CONFLICT", current } };
}

/** Deletes a series (what it posted stays). Deleting it again is a success (ADR 0032). */
export async function deleteRecurring(d1: D1Database, userId: string, id: string): Promise<Result<null>> {
  const db = createDb(d1);
  const [row] = await db.update(recurringSeries).set({ deletedAt: Date.now(), updatedAt: Date.now() }).where(owned(userId, id)).returning({ id: recurringSeries.id });
  if (row) return { ok: true, value: null };
  const gone = await db
    .select({ id: recurringSeries.id })
    .from(recurringSeries)
    .where(and(eq(recurringSeries.id, id), eq(recurringSeries.userId, userId), isNotNull(recurringSeries.deletedAt)))
    .get();
  return gone ? { ok: true, value: null } : { ok: false, error: { kind: "NOT_FOUND" } };
}

export type Db = ReturnType<typeof createDb>;

/** Occurrence `index` of a series (due on `date`) as a transaction insert. Posting the same occurrence twice adds nothing (unique index). */
export function occurrenceInsert(db: Db, row: Row, date: string, today: string) {
  const localDate = date <= today ? date : today;
  // Noon UTC of the day: only orders rows within the day; the date itself is `local_date`.
  const occurredAt = Date.parse(`${localDate}T12:00:00Z`);
  return db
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
    .onConflictDoNothing();
}

/**
 * Moves the series on to occurrence `to`, only while it is exactly as read: same next occurrence and the same
 * `updated_at` (a skip, a pause, an edit or a delete since all change it), still live and, for the cron (`queue`),
 * still set to post by itself, not paused and not blocked. A post sends this first, then GUARD_MISSED, then the
 * occurrence inserts, in one batch: if the series changed, the batch fails at the guard and nothing is posted.
 * A post that lands resets the failure count and any block.
 */
export function moveOn(db: Db, row: Row, to: number, queue = false) {
  return db
    .update(recurringSeries)
    .set({ nextIndex: to, nextDue: dueAt(row, row.endDate, to), blockedReason: null, failCount: 0, updatedAt: Date.now() })
    .where(
      and(
        eq(recurringSeries.id, row.id),
        eq(recurringSeries.userId, row.userId),
        eq(recurringSeries.nextIndex, row.nextIndex),
        eq(recurringSeries.updatedAt, row.updatedAt),
        isNull(recurringSeries.deletedAt),
        queue
          ? and(eq(recurringSeries.autoPost, true), isNull(recurringSeries.pausedAt), isNull(recurringSeries.blockedReason))
          : undefined,
      ),
    );
}

/** Add the next occurrence now (the "Add" tap on a due bill). Returns the transaction and the series, moved on. */
export async function postNext(d1: D1Database, userId: string, id: string): Promise<Result<{ transaction: Transaction | null; series: RecurringSeries }>> {
  const row = await findRow(d1, userId, id);
  if (!row) return { ok: false, error: { kind: "NOT_FOUND" } };
  if (row.nextDue === null) return { ok: false, error: { kind: "ENDED" } };
  const issues = await checkRefs(d1, userId, row, false);
  if (issues.length) return { ok: false, error: { kind: "INVALID", issues } };
  const settings = await getDaySettings(d1, userId);
  const db = createDb(d1);
  let inserted: (typeof transactions.$inferSelect)[];
  try {
    [, , inserted] = await db.batch([
      moveOn(db, row, row.nextIndex + 1),
      db.run(GUARD_MISSED),
      occurrenceInsert(db, row, row.nextDue, todayIn(settings.timezone)).returning(),
    ]);
  } catch (e) {
    if (!isGuardMissed(e)) throw e;
    // Skipped, paused, edited or deleted since the read (another device, or the cron): nothing was posted.
    const now = await findRow(d1, userId, id);
    return now ? { ok: false, error: { kind: "CONFLICT", current: toSeries(now) } } : { ok: false, error: { kind: "NOT_FOUND" } };
  }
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
