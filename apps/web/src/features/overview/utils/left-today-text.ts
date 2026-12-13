import { formatMoney } from "@trace/shared/money";
import type { PlanSummary } from "@trace/shared/money-plan-schemas";
import type { LimitStatus, Overview } from "@trace/shared/overview";
import { nextMonthText, perDayText } from "@trace/shared/plan-text";

const money = (p: number) => formatMoney(p, { whole: true });

export type LeftTodayText = {
  label: string;
  /** The big figure's words, e.g. "₹610" or "₹200 over". */
  figure: string;
  /** Under the figure; null when the month's figure is the big one. */
  line: string | null;
  /** Left to spend today is shown (so the month line sits under it). */
  today: boolean;
};

/** Home's no-plan hero, under the week's spending: "Today: ₹610 left of ₹1,000" (or "₹200 over ₹1,000"). Null without a daily amount. */
export function todayLimitLine(daily: LimitStatus | null): string | null {
  if (!daily) return null;
  return daily.left < 0 ? `Today: ${money(-daily.left)} over ${money(daily.limit)}` : `Today: ${money(daily.left)} left of ${money(daily.limit)}`;
}

/**
 * The words of Home's plan hero. A daily amount of the person's own (Plan setup) wins over the plan's per-day figure
 * for left today and for the amount the line under it quotes. Over plan with no per-day figure reads "more than planned".
 */
export function leftTodayText(overview: Overview, plan: PlanSummary): LeftTodayText {
  const own = plan.usesDailyLimit ? overview.limits.daily : null;
  const leftToday = own ? own.left : plan.leftToday;
  const over = plan.overBy !== null && plan.overBy > 0;
  const perDay = own ? `your ${money(own.limit)} a day` : perDayText(plan.perDay, plan.daysLeft)?.toLowerCase();
  const line = over ? `${money(plan.overBy ?? 0)} more than planned this month. ${nextMonthText(plan.daysLeft)}` : `${money(plan.leftToSpend)} left this month${perDay ? ` · ${perDay}` : ""}`;
  if (leftToday !== null) return { label: "Left to spend today", figure: leftToday >= 0 ? money(leftToday) : `${money(-leftToday)} over`, line, today: true };
  if (over) return { label: "More than planned this month", figure: money(plan.overBy ?? 0), line, today: false };
  return { label: "Left to spend this month", figure: money(plan.leftToSpend), line: null, today: false };
}
