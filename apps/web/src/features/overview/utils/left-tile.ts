import type { PlanSummary } from "@trace/shared/money-plan-schemas";
import type { Overview } from "@trace/shared/overview";
import { leftTodayText } from "./left-today-text";

export type LeftTile = {
  label: string;
  /** The figure, already formatted (mask it before showing). */
  figure: string;
  /** The line under it: "of ₹1,850 for today", "left this month". */
  note: string;
  /** How much of the day's amount is left, 0 to 100; null for a month figure, or when past the amount. */
  percentLeft: number | null;
};

/** Home's ember tile from the plan: today's figure when there is one, else the month's. Null without a plan (the tile then invites you to set one up). */
export function leftTile(overview: Overview, plan: PlanSummary): LeftTile {
  const text = leftTodayText(overview, plan);
  const own = plan.usesDailyLimit ? overview.limits.daily : null;
  const left = own ? own.left : plan.leftToday;
  const perDay = own ? own.limit : plan.perDay;
  const percentLeft = text.today && perDay && left !== null && left >= 0 ? Math.min(100, Math.round((left / perDay) * 100)) : null;
  if (text.today) return { label: text.over ? "Past today's amount" : "Left today", figure: text.figure, note: text.of ? `${text.of} for today` : "over today's amount", percentLeft };
  return { label: text.label.replace("Left to spend", "Left"), figure: text.figure, note: text.month ? `${text.month.rest}` : (text.daysToGo ?? ""), percentLeft: null };
}
