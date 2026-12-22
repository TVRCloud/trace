import { type Budget, budgetLevel, sortBudgets } from "@trace/shared/budgets";
import type { Paise } from "@trace/shared/money";

export type BudgetTone = "good" | "warn" | "bad" | "quiet";
export type BudgetView = {
  id: string;
  categoryId: string;
  status: { label: string; tone: BudgetTone };
  spent: Paise;
  limit: Paise;
  /** Whole percent of the limit used (can pass 100). */
  percent: number;
  /** The bar's fill, 0 to 100. */
  fill: number;
  /** The line under the name: "₹1,150 left this month", "₹420 over", "Paused". */
  note: string;
};

const STATUS = {
  ok: { label: "On track", tone: "good" },
  near: { label: "Almost there", tone: "warn" },
  over: { label: "Over", tone: "bad" },
  paused: { label: "Paused", tone: "quiet" },
} as const;

/** One row of Home's Budgets card from a budget (the plan's month read): the status tag from `budgetLevel`, the percent used and the line under the name. `format` writes money. */
export function budgetView(b: Budget, format: (p: Paise) => string): BudgetView {
  const level = budgetLevel(b);
  const left = b.limit - b.spent;
  const percent = b.limit > 0 ? Math.round((b.spent / b.limit) * 100) : b.spent > 0 ? 100 : 0;
  return {
    id: b.id,
    categoryId: b.categoryId,
    status: STATUS[level],
    spent: b.spent,
    limit: b.limit,
    percent,
    fill: Math.min(100, percent),
    note: level === "paused" ? "Paused" : left < 0 ? `${format(-left)} over` : left === 0 ? "Used up" : `${format(left)} left this month`,
  };
}

/** The budgets Home lists: over first, then near, then on track, then paused, at most `limit`. */
export function homeBudgets(budgets: readonly Budget[], limit: number): { shown: Budget[]; total: number } {
  return { shown: sortBudgets(budgets).slice(0, limit), total: budgets.length };
}
