import { addDays } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { weekChange } from "@trace/shared/weekly-review";

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

function dayMonth(date: string): string {
  const [, m, d] = date.split("-").map(Number);
  return `${d} ${MONTHS[(m ?? 1) - 1]}`;
}

/** "7 Dec to 13 Dec" (with the year when the week is not in `today`'s year). */
export function weekRangeText(from: string, to: string, today: string): string {
  const year = from.slice(0, 4) === today.slice(0, 4) ? "" : ` ${from.slice(0, 4)}`;
  return `${dayMonth(from)} to ${dayMonth(to)}${year}`;
}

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
