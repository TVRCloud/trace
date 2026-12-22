import { formatWhole, type Paise } from "@trace/shared/money";
import { comparisonText, type Overview } from "@trace/shared/overview";
import { percentChange, percentText } from "./percent";

export type WeekTile = {
  /** The figure, formatted (mask it before showing). */
  figure: string;
  /** "₹230 less than this time last week" (as the Android app). */
  note: string;
  /** The percent chip; null when there is nothing to compare with or nothing moved. Spending less is good news. */
  chip: { tone: "good" | "bad"; direction: "up" | "down"; text: string } | null;
};

/** The "Spent this week" tile: the week's spending, how it compares with the same point last week, and a percent chip when there is a comparison. */
export function weekTile(week: Pick<Overview["week"], "spent" | "previousSpent">): WeekTile {
  const change = percentChange(week.spent, week.previousSpent);
  const moved = change !== null && Math.round(change) !== 0;
  return {
    figure: formatWhole(week.spent as Paise),
    note: comparisonText(week, "week", formatWhole),
    chip: moved ? { tone: change < 0 ? "good" : "bad", direction: change < 0 ? "down" : "up", text: percentText(change) } : null,
  };
}
