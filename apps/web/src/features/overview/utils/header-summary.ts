import { formatWhole } from "@trace/shared/money";
import type { Overview } from "@trace/shared/overview";
import { leftTodayText } from "./left-today-text";

/**
 * The one line under Home's greeting: what is left to spend (today, else this month) or, without a plan, what was spent
 * this month, then what waits in Review. "₹1,240 left to spend today. 4 payments still need your check." `mask` hides amounts.
 * Either half can stand alone.
 */
export function homeSummary({ overview, reviewCount, mask }: { overview: Overview; reviewCount: number; mask: (text: string) => string }): string {
  const parts: string[] = [];
  const plan = overview.plan;
  if (plan) {
    const t = leftTodayText(overview, plan);
    if (t.today) parts.push(t.over ? `${mask(t.figure)} past today's amount.` : `${mask(t.figure)} left to spend today.`);
    else if (t.label === "More than planned this month") parts.push(`${mask(t.figure)} more than planned this month.`);
    else parts.push(`${mask(t.figure)} left to spend this month.`);
  } else if (overview.month.spent > 0) {
    parts.push(`${mask(formatWhole(overview.month.spent))} spent this month.`);
  }
  if (reviewCount > 0) parts.push(reviewCount === 1 ? "1 payment still needs your check." : `${reviewCount} payments still need your check.`);
  return parts.length ? parts.join(" ") : "Nothing spent yet this month.";
}
