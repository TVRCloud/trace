import { addDays } from "./accounts";
import { startOfWeek } from "./dates";
import type { Paise } from "./money";
import type { WeeklySplit } from "./money-plan-schemas";

// Weekly review (issue #42): one week of spending in plain numbers, worked out
// when asked (never stored) from the person's transactions. A week runs from
// their week start; the review of a running week counts up to today.

export const WEEKLY_TOP_CATEGORIES = 5;
export const WEEKLY_BIGGEST = 3;

export type WeeklyReview = {
  /** First day of the week, YYYY-MM-DD. */
  from: string;
  /** Last day counted: the week's last day, or today when the week is still running. */
  to: string;
  /** True while the week has not ended yet. */
  running: boolean;
  spent: Paise;
  income: Paise;
  /** Spent in the week before, over the same number of days. */
  previousSpent: Paise;
  topCategories: { categoryId: string | null; spent: Paise }[];
  biggest: { id: string; payee: string | null; categoryId: string | null; amount: Paise; localDate: string }[];
  /** Days spent more than the daily limit; null when no daily limit is set. */
  daysOverLimit: number | null;
  /** Budgets (this month's) at or past their warning level. */
  budgetsNearLimit: { categoryId: string; spent: Paise; limit: Paise; over: boolean }[];
  /** Needs and wants this week and the wants share of take-home this month (ADR 0036); null when the split is off or there is no plan income. */
  split: WeeklySplit | null;
};

/** The first day of the week a date falls in, for a `?week=` that may be any day. */
export function weekStartOf(date: string, weekStartsOn: number): string {
  return startOfWeek(date, weekStartsOn);
}

/** The last day of the week starting `from`. */
export function weekEnd(from: string): string {
  return addDays(from, 6);
}

/** "Less than the week before" in words for the review header; same wording idea as the Overview caption. */
export function weekChange(spent: Paise, previousSpent: Paise): { direction: "less" | "more" | "same" | "none"; amount: Paise } {
  if (spent === 0 && previousSpent === 0) return { direction: "none", amount: 0 };
  const diff = spent - previousSpent;
  return { direction: diff === 0 ? "same" : diff < 0 ? "less" : "more", amount: Math.abs(diff) };
}
