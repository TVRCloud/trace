import { addDays } from "@trace/shared/accounts";
import { dayRangeText } from "@trace/shared/dates";
import { formatMoney } from "@trace/shared/money";
import { weekChange } from "@trace/shared/weekly-review";

/** "2 Nov – 8 Nov" (an en dash; with the year on both ends when the week is not in `today`'s year). */
export const weekRangeText = (from: string, to: string, today: string): string => dayRangeText(from, to, today);

/** The week before / after a week start. */
export const shiftWeek = (from: string, weeks: number): string => addDays(from, weeks * 7);

/** "₹X less than the week before", "Same as the week before", "Nothing spent in either week"; "so far" while the week runs. */
export function changeText(spent: number, previousSpent: number, running: boolean): string {
  const { direction, amount } = weekChange(spent, previousSpent);
  const tail = running ? " so far" : "";
  if (direction === "none") return "Nothing spent in either week";
  if (direction === "same") return `Same as the week before${tail}`;
  return `${formatMoney(amount, { whole: true })} ${direction} than the week before${tail}`;
}
