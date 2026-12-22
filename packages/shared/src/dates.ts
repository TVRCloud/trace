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

/** Adds days to a YYYY-MM-DD date, in UTC so it never shifts by a time zone. */
export function addDays(date: string, days: number): string {
  const d = new Date(`${date}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

/** Today (or `date`) as YYYY-MM-DD in this device's time zone. */
export function localDate(date = new Date()): string {
  const y = date.getFullYear();
  const m = String(date.getMonth() + 1).padStart(2, "0");
  const d = String(date.getDate()).padStart(2, "0");
  return `${y}-${m}-${d}`;
}

/** Today's date in a time zone, as YYYY-MM-DD. */
export function todayIn(timeZone: string, now = new Date()): string {
  return new Intl.DateTimeFormat("en-CA", { timeZone, year: "numeric", month: "2-digit", day: "2-digit" }).format(now);
}

/** The month it is now in a time zone, as YYYY-MM. */
export function currentMonthIn(timeZone: string, nowMs: number): string {
  return todayIn(timeZone, new Date(nowMs)).slice(0, 7);
}

const SHORT_MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
/** "Jul" from a YYYY-MM month or a YYYY-MM-DD date. */
export function shortMonth(date: string): string {
  return SHORT_MONTHS[Number(date.slice(5, 7)) - 1] ?? "";
}

const SHORT_WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];

/**
 * The one short day format (the Android app's `shortDay`): "19 Nov", with the year when the date is not in `today`'s
 * year ("19 Nov 2025"); `weekday` puts the day first ("Mon 3 Nov"); `year` forces it on or off.
 */
export function shortDay(date: string, today: string, options: { weekday?: boolean; year?: boolean } = {}): string {
  const [y, m, d] = date.split("-").map(Number);
  const withYear = options.year ?? y !== Number(today.slice(0, 4));
  const day = `${d} ${SHORT_MONTHS[(m ?? 1) - 1]}${withYear ? ` ${y}` : ""}`;
  return options.weekday ? `${SHORT_WEEKDAYS[weekday(date)]} ${day}` : day;
}

/**
 * "5 Oct – 12 Oct" (an en dash), or one day when both ends are the same. When the ends fall in different years, or
 * either is outside `today`'s year, both carry the year ("28 Dec 2025 – 3 Jan 2026").
 */
export function dayRangeText(from: string, to: string, today: string): string {
  if (from === to) return shortDay(from, today);
  const year = from.slice(0, 4) !== to.slice(0, 4) || from.slice(0, 4) !== today.slice(0, 4);
  return `${shortDay(from, today, { year })} – ${shortDay(to, today, { year })}`;
}
