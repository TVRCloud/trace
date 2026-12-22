import { formatWhole, type Paise } from "@trace/shared/money";
import { comparisonText, type Overview } from "@trace/shared/overview";

export type WeekTile = {
  /** The figure, formatted (mask it before showing). */
  figure: string;
  /** "₹230 less than this time last week" (as the Android app, which has no percent chip). */
  note: string;
};

/** The "Spent this week" tile: the week's spending and how it compares with the same point last week, in words. */
export function weekTile(week: Pick<Overview["week"], "spent" | "previousSpent">): WeekTile {
  return { figure: formatWhole(week.spent as Paise), note: comparisonText(week, "week", formatWhole) };
}
