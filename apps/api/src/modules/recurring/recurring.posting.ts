import type { D1Database } from "@cloudflare/workers-types";
import { recurringSeries, transactions } from "@trace/db";
import { newId } from "@trace/shared";
import { todayIn } from "@trace/shared/overview";
import { dueAt } from "@trace/shared/recurring";
import type { RecurringSeries } from "@trace/shared/recurring";
import type { Transaction } from "@trace/shared/transactions";
import { and, eq, isNull } from "drizzle-orm";
import { createDb } from "../../lib/db";
import { GUARD_MISSED, isGuardMissed } from "../../lib/saves";
import { getDaySettings } from "../settings/settings.service";
import { checkRefs, toTransaction } from "../transactions/transactions.service";
import { type Result, type Row, findRow, owned, toSeries } from "./recurring.service";

// Posting a recurring series' occurrences (ADR 0029): the "Add" and "Skip" taps, and the inserts the cron reuses.
// The rule itself (create, edit, delete) is in recurring.service.ts.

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

/** The answer for a post of `occurrence` when the series is already past it and that date was posted; null otherwise. */
async function alreadyPosted(d1: D1Database, userId: string, row: Row, occurrence: string) {
  if (row.nextDue !== null && row.nextDue <= occurrence) return null;
  const posted = await createDb(d1)
    .select()
    .from(transactions)
    .where(and(eq(transactions.userId, userId), eq(transactions.recurringId, row.id), eq(transactions.recurringDate, occurrence), isNull(transactions.deletedAt)))
    .get();
  return posted ? ({ ok: true, value: { transaction: toTransaction(posted), series: toSeries(row) } } as const) : null;
}

/**
 * Add the next occurrence now (the "Add" tap on a due bill). Returns the transaction and the series, moved on.
 * With `occurrence` (the due date the person saw) a retry is safe, like skip: when the series is already past that
 * date and that date was posted, the answer is the existing transaction and the series as it is, nothing is posted
 * twice. A date that was skipped (or cut off by the end date), or a series behind it, is a CONFLICT with the series.
 * Without it the post applies to whatever is next (old app builds).
 */
export async function postNext(
  d1: D1Database,
  userId: string,
  id: string,
  occurrence?: string,
): Promise<Result<{ transaction: Transaction | null; series: RecurringSeries }>> {
  const row = await findRow(d1, userId, id);
  if (!row) return { ok: false, error: { kind: "NOT_FOUND" } };
  if (occurrence !== undefined && row.nextDue !== occurrence) {
    return (await alreadyPosted(d1, userId, row, occurrence)) ?? { ok: false, error: { kind: "CONFLICT", current: toSeries(row) } };
  }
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
    if (!now) return { ok: false, error: { kind: "NOT_FOUND" } };
    // Two tries of the same tap in flight: the loser lands here after the winner posted that date, and gets the winner's answer.
    if (occurrence !== undefined) {
      const done = await alreadyPosted(d1, userId, now, occurrence);
      if (done) return done;
    }
    return { ok: false, error: { kind: "CONFLICT", current: toSeries(now) } };
  }
  const fresh = await findRow(d1, userId, id);
  return { ok: true, value: { transaction: inserted[0] ? toTransaction(inserted[0]) : null, series: toSeries(fresh!) } };
}

/**
 * Skip the next occurrence: the series moves on without a transaction. With `occurrence` (the due date the person saw)
 * a retry is safe (ADR 0032): when the series has already moved past that date (the first try landed and the answer
 * was lost) the answer is the series as it is, and nothing is skipped twice. If that date was posted instead, or the
 * end date now falls before it, the answer is a CONFLICT with the series, so a client does not say "Skipped". A series
 * that is somehow behind that date is a CONFLICT. Without it, the skip is applied to whatever is next.
 */
export async function skipNext(d1: D1Database, userId: string, id: string, occurrence?: string): Promise<Result<RecurringSeries>> {
  const row = await findRow(d1, userId, id);
  if (!row) return { ok: false, error: { kind: "NOT_FOUND" } };
  if (occurrence !== undefined && row.nextDue !== occurrence) {
    if (row.nextDue === null || row.nextDue > occurrence) {
      // Moved past it by a skip (this retry): the series as it is. Moved past by a post, or the end date cut it off: not skipped.
      const posted = await createDb(d1)
        .select({ id: transactions.id })
        .from(transactions)
        .where(and(eq(transactions.userId, userId), eq(transactions.recurringId, id), eq(transactions.recurringDate, occurrence)))
        .get();
      const cutOff = row.endDate !== null && occurrence > row.endDate;
      return posted || cutOff ? { ok: false, error: { kind: "CONFLICT", current: toSeries(row) } } : { ok: true, value: toSeries(row) };
    }
    return { ok: false, error: { kind: "CONFLICT", current: toSeries(row) } };
  }
  if (row.nextDue === null) return { ok: false, error: { kind: "ENDED" } };
  const after = row.nextIndex + 1;
  const [updated] = await createDb(d1)
    .update(recurringSeries)
    .set({ nextIndex: after, nextDue: dueAt(row, row.endDate, after), updatedAt: Date.now() })
    .where(and(owned(userId, id), eq(recurringSeries.nextIndex, row.nextIndex)))
    .returning();
  return { ok: true, value: toSeries(updated ?? (await findRow(d1, userId, id))!) };
}
