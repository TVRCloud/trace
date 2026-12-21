import { addDays, daysBetween, eachDay, sameDayLastMonth, startOfMonth, startOfWeek } from "./dates";
import type { Account } from "./accounts";
import type { Paise } from "./money";
import type { PlanSummary } from "./money-plan-schemas";
import type { Transaction } from "./transactions";

// Kept so existing imports work; the date helpers live in dates.ts.
export { todayIn } from "./dates";

// Overview (issue #21): what the hero and cards show, worked out from daily
// totals. "This week" starts on your week start (the old app always used
// Monday); "last week" is compared up to the same day.

export type DailyTotal = { date: string; spent: Paise; income: Paise };

export type Period = {
  from: string;
  spent: Paise;
  income: Paise;
  /** Spent over the same stretch of the previous week or month ("this time last week"). */
  previousSpent: Paise;
  /** Every day of the period up to today (the week: all 7 days, later ones 0). */
  days: { date: string; spent: Paise; future: boolean }[];
};

/** One spend limit: what is set, what is spent so far in its day or week, and what is left (negative when over). */
export type LimitStatus = { limit: Paise; spent: Paise; left: Paise };
export type SpendLimits = { daily: LimitStatus | null; weekly: LimitStatus | null };

export type Overview = {
  today: string;
  week: Period;
  month: Period & { usualDay: Paise };
  byCategory: { categoryId: string; spent: Paise }[];
  recent: Transaction[];
  /** This month's active budgets in total (count includes paused ones). */
  budgets: { count: number; limit: Paise; spent: Paise };
  /** The daily and weekly limits from Settings with how much is used (null when not set). */
  limits: SpendLimits;
  reviewCount: number;
  /** Left to spend this month (ADR 0036), from the same function as GET /api/plan; null when there is no figure. */
  plan: PlanSummary | null;
  /** Every live account with its balance (the same list as GET /api/accounts), so Home needs no second request. */
  accounts: Account[];
  /** Bills (recurring series) due today or earlier, or in the next 3 days; at most 20. */
  billsDue: number;
  /** The first day of the person's week (0 Sunday), from Settings, for the weekly recap row. */
  weekStartsOn: number;
  /** Whether any notification is unread, for the bell's dot (ADR 0038). */
  hasUnread: boolean;
};

/** The earliest day the overview needs totals for: the start of last week or last month, whichever is first. */
export function overviewStart(today: string, weekStartsOn: number): string {
  const lastWeek = addDays(startOfWeek(today, weekStartsOn), -7);
  const lastMonth = startOfMonth(sameDayLastMonth(today));
  return lastWeek < lastMonth ? lastWeek : lastMonth;
}

function sum(daily: Map<string, DailyTotal>, from: string, to: string, key: "spent" | "income"): Paise {
  let total = 0;
  for (const d of eachDay(from, to)) total += daily.get(d)?.[key] ?? 0;
  return total;
}

/** The week and month figures from daily totals (days with no money can be left out). */
export function summarize(totals: readonly DailyTotal[], today: string, weekStartsOn: number): Pick<Overview, "today" | "week" | "month"> {
  const daily = new Map(totals.map((t) => [t.date, t]));
  const weekFrom = startOfWeek(today, weekStartsOn);
  const monthFrom = startOfMonth(today);
  const weekDays = eachDay(weekFrom, addDays(weekFrom, 6)).map((date) => ({ date, spent: daily.get(date)?.spent ?? 0, future: date > today }));
  const monthDays = eachDay(monthFrom, today).map((date) => ({ date, spent: daily.get(date)?.spent ?? 0, future: false }));
  const lastWeekFrom = addDays(weekFrom, -7);
  const monthSpent = sum(daily, monthFrom, today, "spent");
  return {
    today,
    week: {
      from: weekFrom,
      spent: sum(daily, weekFrom, today, "spent"),
      income: sum(daily, weekFrom, today, "income"),
      previousSpent: sum(daily, lastWeekFrom, addDays(lastWeekFrom, daysBetween(weekFrom, today) - 1), "spent"),
      days: weekDays,
    },
    month: {
      from: monthFrom,
      spent: monthSpent,
      income: sum(daily, monthFrom, today, "income"),
      previousSpent: sum(daily, startOfMonth(sameDayLastMonth(today)), sameDayLastMonth(today), "spent"),
      days: monthDays,
      usualDay: Math.round(monthSpent / daysBetween(monthFrom, today)),
    },
  };
}

/** How much of the daily and weekly limits is used, from the week's days (today is one of them). */
export function spendLimits(
  week: Pick<Period, "spent" | "days">,
  today: string,
  limits: { dailyLimit: Paise | null; weeklyLimit: Paise | null },
): SpendLimits {
  const status = (limit: Paise | null, spent: Paise): LimitStatus | null => (limit === null ? null : { limit, spent, left: limit - spent });
  return {
    daily: status(limits.dailyLimit, week.days.find((d) => d.date === today)?.spent ?? 0),
    weekly: status(limits.weeklyLimit, week.spent),
  };
}

/** The hero's caption (as the Android app): "₹X less than this time last week", "Same as this time last month", "Nothing was spent this time last week", "Nothing spent yet this week". */
export function comparisonText(period: Pick<Period, "spent" | "previousSpent">, unit: "week" | "month", format: (p: Paise) => string): string {
  if (period.spent === 0 && period.previousSpent === 0) return `Nothing spent yet this ${unit}`;
  if (period.previousSpent === 0) return `Nothing was spent this time last ${unit}`;
  const diff = period.spent - period.previousSpent;
  if (diff === 0) return `Same as this time last ${unit}`;
  return `${format(Math.abs(diff))} ${diff < 0 ? "less" : "more"} than this time last ${unit}`;
}
