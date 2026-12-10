import type { D1Database } from "@cloudflare/workers-types";
import { budgets, categories } from "@trace/db";
import { type Budget, type BudgetMonth, type UpdateBudgetInput, carriedOver, type createBudgetSchema } from "@trace/shared/budgets";
import { addMonths } from "@trace/shared/dates";
import { and, eq, isNotNull, isNull, sql } from "drizzle-orm";
import type { z } from "zod";
import { createDb } from "../../lib/db";
import { alreadyApplied, isUniqueError } from "../../lib/saves";

// Budgets (issue #22). Spend per category is summed from transactions for the
// month; rollover adds last month's leftover for the same category.

type Row = typeof budgets.$inferSelect;
export type BudgetError = "NOT_FOUND" | "EXISTS" | "BAD_CATEGORY" | "ID_TAKEN" | "CONFLICT";
export type Result<T> = { ok: true; value: T; created?: boolean } | { ok: false; error: BudgetError; current?: Budget };

function spentByCategory(db: ReturnType<typeof createDb>, userId: string, month: string) {
  return db.all<{ categoryId: string; spent: number }>(sql`
    select category_id as categoryId, sum(amount) as spent from transactions
     where user_id = ${userId} and deleted_at is null and type = 'expense'
       and local_date >= ${`${month}-01`} and local_date <= ${`${month}-31`}
     group by category_id`);
}

/** Every budget for a month with what's been spent and what rolled over. One D1 round trip. */
export async function listBudgets(d1: D1Database, userId: string, month: string): Promise<BudgetMonth> {
  const db = createDb(d1);
  const prev = addMonths(month, -1);
  const live = (m: string) => and(eq(budgets.userId, userId), isNull(budgets.deletedAt), eq(budgets.month, m));
  const [rows, prevRows, spent, prevSpent] = await Promise.all([
    db.select().from(budgets).where(live(month)),
    db.select().from(budgets).where(live(prev)),
    spentByCategory(db, userId, month),
    spentByCategory(db, userId, prev),
  ]);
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
  if (existing.deletedAt) await db.update(budgets).set({ deletedAt: null, updatedAt: Date.now() }).where(eq(budgets.id, id));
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

/** This month's active budgets in total, for the Overview's Budgets tile. */
export async function budgetSummary(d1: D1Database, userId: string, month: string): Promise<{ count: number; limit: number; spent: number }> {
  const { budgets: list } = await listBudgets(d1, userId, month);
  const active = list.filter((b) => b.active);
  return { count: list.length, limit: active.reduce((s, b) => s + b.limit, 0), spent: active.reduce((s, b) => s + b.spent, 0) };
}

