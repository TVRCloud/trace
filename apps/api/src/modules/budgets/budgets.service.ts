import type { D1Database } from "@cloudflare/workers-types";
import { budgets, categories, transactions, userSettings } from "@trace/db";
import { type Budget, type BudgetMonth, type UpdateBudgetInput, carriedOver, currentMonthIn, isCurrentMonthSomewhere } from "@trace/shared/budgets";
import type { createBudgetSchema } from "@trace/shared/budgets-schemas";
import { addMonths } from "@trace/shared/dates";
import { newId } from "@trace/shared/id";
import { DEFAULT_SETTINGS } from "@trace/shared/settings";
import { and, eq, getTableColumns, gte, isNotNull, isNull, lte, notExists, sql } from "drizzle-orm";
import type { z } from "zod";
import { createDb } from "../../lib/db";
import { GUARD_MISSED, alreadyApplied, isGuardMissed, isUniqueError } from "../../lib/saves";

// Budgets (issue #22). Spend per category is summed from transactions for the
// month; rollover adds last month's leftover for the same category. A budget
// repeats month after month until it is deleted (ADR 0035): see carryForward.

type Row = typeof budgets.$inferSelect;
export type BudgetError = "NOT_FOUND" | "EXISTS" | "BAD_CATEGORY" | "ID_TAKEN" | "CONFLICT";
export type Result<T> = { ok: true; value: T; created?: boolean } | { ok: false; error: BudgetError; current?: Budget };

/** Spent per category in a month. Built with the query builder, so it can go in a D1 batch (GET /api/plan). */
export function spentByCategory(db: ReturnType<typeof createDb>, userId: string, month: string) {
  return db
    .select({ categoryId: sql<string>`${transactions.categoryId}`, spent: sql<number>`sum(${transactions.amount})` })
    .from(transactions)
    .where(
      and(
        eq(transactions.userId, userId),
        isNull(transactions.deletedAt),
        eq(transactions.type, "expense"),
        gte(transactions.localDate, `${month}-01`),
        lte(transactions.localDate, `${month}-31`),
      ),
    )
    .groupBy(transactions.categoryId);
}

/** A month's live budget rows (batchable). */
export function budgetRows(db: ReturnType<typeof createDb>, userId: string, month: string) {
  return db.select().from(budgets).where(and(eq(budgets.userId, userId), isNull(budgets.deletedAt), eq(budgets.month, month)));
}

/**
 * A budget repeats until it is ended (ADR 0035). The person's current month (in their time zone), when it has no
 * budget row at all (live or deleted), copies the live budgets of the latest earlier month that has any row, leaving
 * out budgets whose category is deleted or archived. Never a past or future month: browsing them writes nothing.
 * Deleting budgets is how they end: a month whose budgets were all deleted keeps its deleted rows, so it is not filled
 * again, and the next month copies nothing from it. One read batch, then (only when copying) one write batch: the
 * first INSERT only writes while the month still has no row at all (and its category is there), then GUARD_MISSED, then the rest (a batch is one
 * transaction, so nothing lands between them), then the month read back. A row written or deleted for this month
 * since the read (another request copying, or the person deleting) stops the whole batch.
 */
export async function carryForward(db: ReturnType<typeof createDb>, userId: string, month: string, now: number): Promise<Row[]> {
  if (!isCurrentMonthSomewhere(month, now)) return [];
  const [settings, source, latest] = await db.batch([
    db.select({ timezone: userSettings.timezone }).from(userSettings).where(eq(userSettings.userId, userId)),
    db
      .select(getTableColumns(budgets))
      .from(budgets)
      .innerJoin(categories, eq(categories.id, budgets.categoryId))
      .where(
        and(
          eq(budgets.userId, userId),
          isNull(budgets.deletedAt),
          // The latest month at or before this one with any row; when that is this month, it is already decided.
          sql`${budgets.month} = (select max(${budgets.month}) from ${budgets} where ${budgets.userId} = ${userId} and ${budgets.month} <= ${month})`,
          sql`${budgets.month} < ${month}`,
          isNull(categories.deletedAt),
          isNull(categories.archivedAt),
        ),
      ),
    db
      .select({ month: sql<string | null>`max(${budgets.month})` })
      .from(budgets)
      .where(and(eq(budgets.userId, userId), sql`${budgets.month} <= ${month}`)),
  ]);
  if (month !== currentMonthIn(settings[0]?.timezone ?? DEFAULT_SETTINGS.timezone, now)) return [];
  const readBack = () => db.select().from(budgets).where(and(eq(budgets.userId, userId), isNull(budgets.deletedAt), eq(budgets.month, month)));
  // Nothing to copy can also mean another request copied this month between the caller's read and this one
  // (the latest month with rows is now this month), so answer with what the month holds rather than nothing.
  if (!source.length) return latest[0]?.month === month ? readBack() : [];
  const [first, ...rest] = source.map((r) => ({ ...r, id: newId(), month, createdAt: now, updatedAt: now, deletedAt: null }));
  // Built with the query builder: a raw statement with bound values can't go in a D1 batch (docs/progress.md gotchas).
  const value = <T>(v: T, column: string) => sql<T>`${v}`.as(column);
  const guarded = db.insert(budgets).select(
    db
      .select({
        id: value(first!.id, "id"),
        userId: categories.userId,
        categoryId: categories.id,
        month: value(month, "month"),
        amount: value(first!.amount, "amount"),
        alertPercent: value(first!.alertPercent, "alert_percent"),
        rollover: value(first!.rollover ? 1 : 0, "rollover"),
        active: value(first!.active ? 1 : 0, "active"),
        createdAt: value(now, "created_at"),
        updatedAt: value(now, "updated_at"),
        deletedAt: sql<null>`null`.as("deleted_at"),
      })
      .from(categories)
      .where(
        and(
          eq(categories.id, first!.categoryId),
          eq(categories.userId, userId),
          notExists(db.select({ one: sql`1` }).from(budgets).where(and(eq(budgets.userId, userId), eq(budgets.month, month)))),
        ),
      ),
  );
  try {
    const done = (await db.batch([
      guarded,
      db.run(GUARD_MISSED),
      ...rest.map((r) => db.insert(budgets).values(r)),
      readBack(),
    ] as unknown as Parameters<typeof db.batch>[0])) as readonly unknown[];
    return done.at(-1) as Row[];
  } catch (error) {
    // The month got a row since the read (copied by another request, or decided by the person): nothing was written.
    if (!isGuardMissed(error)) throw error;
    return readBack();
  }
}

/** Every budget for a month with what's been spent and what rolled over; an empty month first gets the budgets that repeat into it. */
export async function listBudgets(d1: D1Database, userId: string, month: string, now = Date.now()): Promise<BudgetMonth> {
  const db = createDb(d1);
  const prev = addMonths(month, -1);
  const [found, prevRows, spent, prevSpent] = await Promise.all([
    budgetRows(db, userId, month),
    budgetRows(db, userId, prev),
    spentByCategory(db, userId, month),
    spentByCategory(db, userId, prev),
  ]);
  const rows = found.length ? found : await carryForward(db, userId, month, now);
  return shapeBudgets(month, rows, prevRows, spent, prevSpent);
}

/** A month's budgets from its rows, last month's rows (rollover) and what was spent per category in each. */
export function shapeBudgets(
  month: string,
  rows: readonly Row[],
  prevRows: readonly Row[],
  spent: readonly { categoryId: string; spent: number }[],
  prevSpent: readonly { categoryId: string; spent: number }[],
): BudgetMonth {
  const spentOf = new Map(spent.map((s) => [s.categoryId, s.spent]));
  const prevSpentOf = new Map(prevSpent.map((s) => [s.categoryId, s.spent]));
  const prevOf = new Map(prevRows.map((r) => [r.categoryId, r]));
  return { month, budgets: rows.map((r) => toBudget(r, spentOf.get(r.categoryId) ?? 0, prevOf.get(r.categoryId), prevSpentOf.get(r.categoryId) ?? 0)) };
}

function toBudget(r: Row, spent: number, prev: Row | undefined, prevSpent: number): Budget {
  const carried = carriedOver(prev ? { amount: prev.amount, spent: prevSpent } : undefined, r.rollover);
  return {
    id: r.id,
    categoryId: r.categoryId,
    month: r.month,
    amount: r.amount,
    alertPercent: r.alertPercent,
    rollover: r.rollover,
    active: r.active,
    carried,
    limit: r.amount + carried,
    spent,
    updatedAt: r.updatedAt,
  };
}

async function one(d1: D1Database, userId: string, id: string): Promise<Budget | null> {
  const row = await createDb(d1)
    .select({ month: budgets.month })
    .from(budgets)
    .where(and(eq(budgets.id, id), eq(budgets.userId, userId)))
    .get();
  if (!row) return null;
  return (await listBudgets(d1, userId, row.month)).budgets.find((b) => b.id === id) ?? null;
}

/** A create whose id is already used: a retry, or Undo of a delete (the row comes back); another person's id is refused. */
async function existingById(d1: D1Database, userId: string, id: string): Promise<Result<Budget> | null> {
  const db = createDb(d1);
  const existing = await db.select().from(budgets).where(eq(budgets.id, id)).get();
  if (!existing) return null;
  if (existing.userId !== userId) return { ok: false, error: "ID_TAKEN" };
  if (existing.deletedAt) {
    try {
      await db.update(budgets).set({ deletedAt: null, updatedAt: Date.now() }).where(eq(budgets.id, id));
    } catch (e) {
      // Another live budget took this category and month since the delete: the Undo can't bring it back.
      if (!isUniqueError(e)) throw e;
      return { ok: false, error: "EXISTS" };
    }
  }
  const budget = await one(d1, userId, id);
  return budget ? { ok: true, value: budget } : { ok: false, error: "NOT_FOUND" };
}

export async function createBudget(d1: D1Database, userId: string, input: z.output<typeof createBudgetSchema>): Promise<Result<Budget>> {
  const db = createDb(d1);
  const known = await existingById(d1, userId, input.id);
  if (known) return known;
  const category = await db
    .select({ kind: categories.kind })
    .from(categories)
    .where(and(eq(categories.id, input.categoryId), eq(categories.userId, userId), isNull(categories.deletedAt)))
    .get();
  if (category?.kind !== "expense") return { ok: false, error: "BAD_CATEGORY" };
  try {
    await db.insert(budgets).values({ ...input, userId });
  } catch (e) {
    if (!isUniqueError(e)) throw e;
    // The same save raced in (same id: ADR 0032), or another budget holds this category and month.
    return (await existingById(d1, userId, input.id)) ?? { ok: false, error: "EXISTS" };
  }
  const budget = await one(d1, userId, input.id);
  return budget ? { ok: true, value: budget, created: true } : { ok: false, error: "NOT_FOUND" };
}

/** Changes a budget. With `base` (the updatedAt it was edited from) the check is part of the UPDATE (ADR 0032). */
export async function updateBudget(d1: D1Database, userId: string, id: string, input: UpdateBudgetInput, base?: number): Promise<Result<Budget>> {
  const db = createDb(d1);
  const scoped = and(eq(budgets.id, id), eq(budgets.userId, userId), isNull(budgets.deletedAt), base === undefined ? undefined : eq(budgets.updatedAt, base));
  const updated = await db.update(budgets).set({ ...input, updatedAt: Date.now() }).where(scoped).returning({ id: budgets.id });
  const budget = await one(d1, userId, id);
  if (updated.length) return budget ? { ok: true, value: budget } : { ok: false, error: "NOT_FOUND" };
  // Nothing matched: gone, or (with a base) changed since. A retry of this same edit is a success.
  if (!budget || base === undefined) return { ok: false, error: "NOT_FOUND" };
  return alreadyApplied(input, budget) ? { ok: true, value: budget } : { ok: false, error: "CONFLICT", current: budget };
}

/** Soft delete; creating with the same id again (Undo) restores it. Deleting it again is a success (ADR 0032). */
export async function deleteBudget(d1: D1Database, userId: string, id: string): Promise<Result<null>> {
  const db = createDb(d1);
  const done = await db
    .update(budgets)
    .set({ deletedAt: Date.now(), updatedAt: Date.now() })
    .where(and(eq(budgets.id, id), eq(budgets.userId, userId), isNull(budgets.deletedAt)))
    .returning({ id: budgets.id });
  if (done.length) return { ok: true, value: null };
  const gone = await db.select({ id: budgets.id }).from(budgets).where(and(eq(budgets.id, id), eq(budgets.userId, userId), isNotNull(budgets.deletedAt))).get();
  return gone ? { ok: true, value: null } : { ok: false, error: "NOT_FOUND" };
}
