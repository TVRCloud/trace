import { formatWhole, type Paise } from "@trace/shared/money";
import { comparisonText, type Overview } from "@trace/shared/overview";

export type WeekTile = {
  /** The figure, formatted (mask it before showing). */
  figure: string;
  /** "₹230 less than this time last week" (as the Android app, which has no percent chip). */
  note: string;
};

/**
 * The "Spent this week" tile: the week's spending and how it compares with the same point last week, in words. With
 * nothing last week and no payment known from before this week (`firstDate`), there is nothing to compare with.
 */
export function weekTile(week: Pick<Overview["week"], "spent" | "previousSpent" | "from">, firstDate?: string | null): WeekTile {
  const untracked = week.previousSpent === 0 && firstDate !== undefined && (firstDate === null || firstDate >= week.from);
  return { figure: formatWhole(week.spent as Paise), note: untracked ? "So far this week" : comparisonText(week, "week", formatWhole) };
}
