import { formatWhole } from "@trace/shared/money";
import type { Trends, TrendsPeriod } from "@/lib/trends";

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

/** "Dec" for "2026-12". */
export const shortMonth = (key: string): string => MONTHS[Number(key.slice(5, 7)) - 1] ?? key;

const dayMonth = (date: string): string => `${Number(date.slice(8, 10))} ${MONTHS[Number(date.slice(5, 7)) - 1]}`;

/** "25 Nov – 24 Dec". */
export const periodRange = (p: Pick<TrendsPeriod, "start" | "end">): string => `${dayMonth(p.start)} – ${dayMonth(p.end)}`;

/** Everything spent in a period, needs and wants and not sorted together. */
export const spentTotal = (p: TrendsPeriod): number => p.spent.needs + p.spent.wants + p.spent.unsorted;

/** "25th", "1st", "22nd". */
export function ordinal(n: number): string {
  const mod100 = n % 100;
  if (mod100 >= 11 && mod100 <= 13) return `${n}th`;
  return `${n}${({ 1: "st", 2: "nd", 3: "rd" } as Record<number, string>)[n % 10] ?? "th"}`;
}

/** "Months start on the 25th", or null when they start on the 1st. */
export const startDayNote = (monthStartsOn: number): string | null => (monthStartsOn === 1 ? null : `Months start on the ${ordinal(monthStartsOn)}.`);

/** The selected period in one line: "25 Nov – 24 Dec · Received ₹95,000 · Spent ₹41,900 · Saved ₹5,000 (5%)". */
export function summaryLine(p: TrendsPeriod): string {
  const parts = [periodRange(p)];
  if (p.income > 0) parts.push(`Received ${formatWhole(p.income)}`);
  parts.push(`Spent ${formatWhole(spentTotal(p))}`);
  parts.push(p.saved < 0 ? `Took out ${formatWhole(-p.saved)} from savings` : `Saved ${formatWhole(p.saved)}${p.savingsRate === null ? "" : ` (${p.savingsRate}%)`}`);
  return parts.join(" · ");
}

/**
 * The chart's text equivalent: "Spent rose from ₹38,000 in Jul to ₹41,900 in Dec (so far)". Months that ended before
 * the first payment are left out, so it never says spending rose from nothing.
 */
export function chartSummary(all: readonly TrendsPeriod[], firstDate: string | null): string {
  const periods = all.filter((p) => firstDate !== null && p.end >= firstDate);
  const first = periods[0];
  const last = periods.at(-1);
  if (!first || !last) return "No months to show yet.";
  if (first === last) return `Spent ${formatWhole(spentTotal(last))} in ${shortMonth(last.key)}${last.current ? " so far" : ""}.`;
  const a = spentTotal(first);
  const b = spentTotal(last);
  const tail = last.current ? " (so far)" : "";
  if (a === b) return `Spent stayed at ${formatWhole(b)} from ${shortMonth(first.key)} to ${shortMonth(last.key)}${tail}.`;
  return `Spent ${b > a ? "rose" : "fell"} from ${formatWhole(a)} in ${shortMonth(first.key)} to ${formatWhole(b)} in ${shortMonth(last.key)}${tail}.`;
}

/** One bar's label for screen readers and the focus readout. */
export function barLabel(p: TrendsPeriod, plain: boolean): string {
  const parts = [`${shortMonth(p.key)}${p.current ? ", so far" : ""}`];
  if (plain) parts.push(`spent ${formatWhole(spentTotal(p))}`);
  else parts.push(`needs ${formatWhole(p.spent.needs)}`, `wants ${formatWhole(p.spent.wants)}`, `not sorted ${formatWhole(p.spent.unsorted)}`);
  parts.push(p.saved < 0 ? `took out ${formatWhole(-p.saved)} from savings` : `saved ${formatWhole(p.saved)}`);
  if (p.income > 0) parts.push(`received ${formatWhole(p.income)}`);
  return parts.join(", ");
}

/** "₹1,800 more than usual", "₹600 less than usual", "Same as usual". No red, no alarm (ADR 0036). */
export function changeText(change: number): string {
  if (change === 0) return "Same as usual";
  return `${formatWhole(Math.abs(change))} ${change > 0 ? "more" : "less"} than usual`;
}

/** A category's spend for the period; below zero (refunds larger than spend) it says so. */
export const categorySpentText = (spent: number): string => (spent < 0 ? `${formatWhole(spent)} (refunds)` : formatWhole(spent));

/** How many full periods the usual (average) covers: the ones before the selected, from the first transaction on. */
export function usualPeriods(data: Pick<Trends, "periods" | "selected" | "firstDate">): number {
  const at = data.periods.findIndex((p) => p.key === data.selected);
  if (at <= 0 || !data.firstDate) return 0;
  const first = data.firstDate;
  return data.periods.slice(0, at).filter((p) => !p.current && p.end >= first).length;
}

/** Column heading for the average: "Usual (5 months)". */
export const usualHeading = (n: number): string => `Usual (${n} ${n === 1 ? "month" : "months"})`;

/** How much history there is: none, the first period only, or enough to compare. */
export function historyState(data: Pick<Trends, "periods" | "firstDate">): "empty" | "one" | "many" {
  if (!data.firstDate) return "empty";
  const first = data.firstDate;
  return data.periods.filter((p) => p.end >= first).length > 1 ? "many" : "one";
}
