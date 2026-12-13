import { formatMoney } from "@trace/shared/money";
import type { PlanSummary } from "@trace/shared/money-plan-schemas";
import type { LimitStatus, Overview } from "@trace/shared/overview";
import { nextMonthText } from "@trace/shared/plan-text";

const money = (p: number) => formatMoney(p, { whole: true });

export type LeftTodayText = {
  label: string;
  /** The big figure, e.g. "₹610" or "₹240" (with `over`). */
  figure: string;
  /** The figure is how far past today's amount, so "over" follows it (never red). */
  over: boolean;
  /** Beside the figure, e.g. "of ₹1,000"; null without a per-day figure. */
  of: string | null;
  /** Under the track, e.g. "₹11,530" + "left this month"; null when the month's figure is the big one. */
  month: { amount: string; rest: string } | null;
  /** "14 days to go", "Last day"; null when the month is over. */
  daysToGo: string | null;
  /** Whether the figure is today's. */
  today: boolean;
};

/** "14 days to go", "Last day". */
export function daysToGoText(daysLeft: number): string | null {
  if (daysLeft < 1) return null;
  return daysLeft === 1 ? "Last day" : `${daysLeft} days to go`;
}

/**
 * The words of Home's plan hero. A daily amount of the person's own (Plan setup) wins over the plan's per-day figure
 * for left today and for the amount "of" quotes. Over plan with no per-day figure reads "more than planned".
 */
export function leftTodayText(overview: Overview, plan: PlanSummary): LeftTodayText {
  const own = plan.usesDailyLimit ? overview.limits.daily : null;
  const leftToday = own ? own.left : plan.leftToday;
  const perDay = own ? own.limit : plan.perDay;
  const overBy = plan.overBy !== null && plan.overBy > 0 ? plan.overBy : null;
  const daysToGo = daysToGoText(plan.daysLeft);
  const month = overBy !== null ? { amount: money(overBy), rest: "more than planned this month" } : { amount: money(plan.leftToSpend), rest: "left this month" };
  if (leftToday !== null) {
    const over = leftToday < 0;
    return { label: over ? "Past today's amount" : "Left to spend today", figure: money(Math.abs(leftToday)), over, of: !over && perDay !== null ? `of ${money(perDay)}` : null, month, daysToGo, today: true };
  }
  if (overBy !== null) return { label: "More than planned this month", figure: money(overBy), over: false, of: null, month: null, daysToGo: nextMonthText(plan.daysLeft), today: false };
  return { label: "Left to spend this month", figure: money(plan.leftToSpend), over: false, of: null, month: null, daysToGo, today: false };
}

/** Home's no-plan hero, under the week comparison: "Today: ₹610 left of ₹1,000" (or "Today: ₹200 over ₹1,000"). Null without a daily amount. */
export function todayLimitLine(daily: LimitStatus | null): string | null {
  if (!daily) return null;
  return daily.left < 0 ? `Today: ${money(-daily.left)} over ${money(daily.limit)}` : `Today: ${money(daily.left)} left of ${money(daily.limit)}`;
}
