import { comparisonText, type Period } from "@trace/shared/overview";
import type { Paise } from "@trace/shared/money";

export type Trend = { direction: "up" | "down" | "flat"; text: string };

/** Spent this month against this time last month: "↓" and "₹2,140 less than this time last month". Spending less is good, so `down` reads green. */
export function spentTrend(month: Pick<Period, "spent" | "previousSpent">, format: (p: Paise) => string): Trend {
  const diff = month.spent - month.previousSpent;
  const text = comparisonText(month, "month", format);
  return { direction: diff === 0 ? "flat" : diff < 0 ? "down" : "up", text };
}

/** Net worth against a month ago, from the daily changes since then (their sum is how far it moved). */
export function netWorthTrend(deltas: readonly { delta: Paise }[], format: (p: Paise) => string): Trend {
  const change = deltas.reduce((sum, d) => sum + d.delta, 0);
  if (change === 0) return { direction: "flat", text: "No change in a month" };
  return { direction: change > 0 ? "up" : "down", text: `${format(Math.abs(change))} ${change > 0 ? "more" : "less"} than a month ago` };
}

/** Saved against the plan's target: the words under the figure, e.g. "₹5,757 to save this month" or "Target reached". */
export function savedLine(saved: Paise, target: Paise, format: (p: Paise) => string): string {
  const toGo = target - saved;
  return toGo <= 0 ? "Target reached" : `${format(toGo)} to save this month`;
}
