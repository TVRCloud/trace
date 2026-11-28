import { addDays } from "./accounts";

// Calendar maths on local dates (YYYY-MM-DD). Done in UTC so a date never
// shifts with the device's time zone; the date itself is already local.

/** 0 Sunday … 6 Saturday. */
export function weekday(date: string): number {
  return new Date(`${date}T00:00:00Z`).getUTCDay();
}

/** The first day of the week holding `date`, for a week that starts on `weekStartsOn`. */
export function startOfWeek(date: string, weekStartsOn: number): string {
  return addDays(date, -((weekday(date) - weekStartsOn + 7) % 7));
}

export function startOfMonth(date: string): string {
  return `${date.slice(0, 7)}-01`;
}

export function daysInMonth(date: string): number {
  const [y, m] = date.split("-").map(Number);
  return new Date(Date.UTC(y ?? 2000, m ?? 1, 0)).getUTCDate();
}

/** The same day last month, clamped to that month's length (31 Mar → 28 Feb). */
export function sameDayLastMonth(date: string): string {
  const [y, m, d] = date.split("-").map(Number);
  const prev = new Date(Date.UTC(y ?? 2000, (m ?? 1) - 2, 1));
  const max = daysInMonth(prev.toISOString().slice(0, 10));
  prev.setUTCDate(Math.min(d ?? 1, max));
  return prev.toISOString().slice(0, 10);
}

/** Days from `from` to `to`, both included. */
export function daysBetween(from: string, to: string): number {
  return Math.round((Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / 86_400_000) + 1;
}

/** Every date from `from` to `to`, both included. */
export function eachDay(from: string, to: string): string[] {
  const out: string[] = [];
  for (let d = from; d <= to; d = addDays(d, 1)) out.push(d);
  return out;
}

/** "YYYY-MM" plus `months` (can be negative). */
export function addMonths(month: string, months: number): string {
  const [y, m] = month.split("-").map(Number);
  const d = new Date(Date.UTC(y ?? 2000, (m ?? 1) - 1 + months, 1));
  return d.toISOString().slice(0, 7);
}
