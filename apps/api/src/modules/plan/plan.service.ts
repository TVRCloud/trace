import type { D1Database } from "@cloudflare/workers-types";
import { currentMonthIn } from "@trace/shared/budgets";
import { type MoneyPlan, nextDueDate, workOutPlan } from "@trace/shared/money-plan";
import type { PlanCore, PlanSeries } from "@trace/shared/money-plan-schemas";
import { todayIn } from "@trace/shared/overview";
import { DEFAULT_SETTINGS } from "@trace/shared/settings";
import { createDb } from "../../lib/db";
import { carryForward, shapeBudgets } from "../budgets/budgets.service";
import { splitOf } from "../settings/settings.service";
import { type PlanData, type PlanReadOptions, readPlan } from "./plan.reads";

// The money plan (ADR 0036): one engine for GET /api/plan, Overview's `plan` and the weekly review's split line.
// One read batch (plan.reads.ts), plus the ADR 0035 fill when the person's current month has no budget row yet.

/** A credit line's dues for the info line: what its cards owe together, named after its first live card. */
function cardDues(rows: PlanData["cards"], today: string): PlanCore["cards"] {
  const lines = new Map<string, { name: string | null; balance: number; dueDay: number | null }>();
  for (const r of rows) {
    const line = lines.get(r.creditLineId) ?? { name: null, balance: 0, dueDay: null };
    line.balance += r.balance;
    if (line.name === null && r.archivedAt === null) {
      line.name = r.name;
      line.dueDay = r.dueDay;
    }
    lines.set(r.creditLineId, line);
  }
  return [...lines]
    .filter(([, l]) => l.name !== null && l.balance < 0)
    .map(([creditLineId, l]) => ({ creditLineId, name: l.name!, owed: -l.balance, dueDate: nextDueDate(today, l.dueDay) }));
}

/** byCategory: spent per category this month up to today, most first (Overview's list, from the same read). */
export type LoadedPlan = { plan: MoneyPlan; dailyLimit: number | null; byCategory: { categoryId: string; spent: number }[] };

/**
 * The plan for `month` (default: the person's current month). Without a month the batch first guesses the default
 * time zone's month and reads again only when the person's own zone is in another month (near a month boundary).
 */
export async function loadPlan(
  d1: D1Database,
  userId: string,
  options: PlanReadOptions & { month?: string; now?: number } = { average: "always" },
): Promise<LoadedPlan> {
  const now = options.now ?? Date.now();
  const db = createDb(d1);
  const given = options.settings;
  let month = options.month ?? currentMonthIn(given?.timezone ?? DEFAULT_SETTINGS.timezone, now);
  let data = await readPlan(db, userId, month, options);
  const row = data.settings[0];
  const settings = given ?? (row && { timezone: row.timezone, dailyLimit: row.dailyLimit, monthlyIncome: row.monthlyIncome, split: splitOf(row) });
  const timezone = settings?.timezone ?? DEFAULT_SETTINGS.timezone;
  if (!options.month && currentMonthIn(timezone, now) !== month) {
    month = currentMonthIn(timezone, now);
    data = await readPlan(db, userId, month, options);
  }
  const { rows, income: incomeRows, first, series, budgets: found, previousBudgets: prevRows, previousSpent: prevSpent, waiting, cards: cardRows, buckets } = data;
  const today = todayIn(timezone, new Date(now));

  const budgetRows = found.length ? found : await carryForward(db, userId, month, now);
  const spent = new Map<string, number>();
  for (const r of rows) if (r.type === "expense" && r.categoryId) spent.set(r.categoryId, (spent.get(r.categoryId) ?? 0) + r.amount);
  const budgets = shapeBudgets(month, budgetRows, prevRows, [...spent].map(([categoryId, s]) => ({ categoryId, spent: s })), prevSpent);
  const bucketOf = new Map(buckets.map((c) => [c.id, c.bucket]));

  // Income per month for the 3 months before, oldest first; months with none count as 0.
  const incomeOf = new Map(incomeRows.map((r) => [r.month, r.amount]));
  const before = [3, 2, 1].map((n) => {
    const d = new Date(Date.UTC(Number(month.slice(0, 4)), Number(month.slice(5, 7)) - 1 - n, 1));
    return incomeOf.get(d.toISOString().slice(0, 7)) ?? 0;
  });

  const core = workOutPlan({
    month,
    today,
    monthlyIncome: settings?.monthlyIncome ?? null,
    split: settings?.split ?? null,
    incomeByMonth: before,
    firstDate: first[0]?.date ?? null,
    rows: rows.map((r) => ({ type: r.type, bucket: r.bucket, fromSavings: !!r.fromSavings, toSavings: !!r.toSavings, toCard: !!r.toCard, date: r.date, amount: r.amount })),
    series: series.map((s): PlanSeries => ({ ...s, fromSavings: !!s.fromSavings, toSavings: !!s.toSavings, toCard: !!s.toCard })),
    budgets: budgets.budgets.map((b) => ({
      categoryId: b.categoryId,
      bucket: bucketOf.get(b.categoryId) ?? null,
      limit: b.limit,
      spent: b.spent,
      active: b.active,
    })),
    waiting: { count: waiting[0]?.count ?? 0, amount: waiting[0]?.amount ?? 0 },
    cards: cardDues(cardRows, today),
  });
  const upToToday = new Map<string, number>();
  for (const r of rows) {
    if (r.type === "expense" && r.categoryId && r.date <= today) upToToday.set(r.categoryId, (upToToday.get(r.categoryId) ?? 0) + r.amount);
  }
  const byCategory = [...upToToday].map(([categoryId, s]) => ({ categoryId, spent: s })).sort((a, b) => b.spent - a.spent);
  return { plan: { ...core, budgets }, dailyLimit: settings?.dailyLimit ?? null, byCategory };
}
