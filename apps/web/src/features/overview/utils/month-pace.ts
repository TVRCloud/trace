import { daysInMonth } from "@trace/shared/dates";

export type MonthPace = {
  /** How much of the month's spendable total is spent, 0 to 100. */
  spentPct: number;
  /** How far through the month today ends, 0 to 100. */
  todayPct: number;
  /** Spending is at or behind where the calendar is. */
  underPace: boolean;
  day: number;
  days: number;
};

/**
 * Where the month's track sits: spent against what the month can take (spent + left to spend; all of it when over),
 * and the pace tick at the end of today. The tick follows calendar days of the month `today` is in; the month start
 * day (wave 3b) swaps only this function's day maths.
 */
export function monthPace(today: string, monthSpent: number, leftToSpend: number): MonthPace {
  const day = Number(today.slice(8));
  const days = daysInMonth(today);
  const total = monthSpent + leftToSpend;
  const spentPct = leftToSpend <= 0 || total <= 0 ? 100 : Math.min(100, Math.max(0, (monthSpent / total) * 100));
  const todayPct = (day / days) * 100;
  return { spentPct, todayPct, underPace: spentPct <= todayPct, day, days };
}
