import { addDays, daysBetween, daysInMonth } from "./dates";
import type { TransactionType } from "./transactions";

export type { CreateRecurringInput, UpdateRecurringInput } from "./recurring-schemas";

// Recurring transactions (issue #41, ADR 0029): a series says "this, every N days,
// weeks, months or years, from this date". Occurrence 0 is the start date; the
// rest are counted from it (a monthly series started on the 31st keeps asking for
// the 31st and lands on the last day of shorter months). All maths is on local
// dates (YYYY-MM-DD), done in UTC so a date never shifts with a time zone.

export const RECURRING_UNITS = ["day", "week", "month", "year"] as const;
export type RecurringUnit = (typeof RECURRING_UNITS)[number];
export const UNIT_LABELS: Record<RecurringUnit, { one: string; many: string }> = {
  day: { one: "day", many: "days" },
  week: { one: "week", many: "weeks" },
  month: { one: "month", many: "months" },
  year: { one: "year", many: "years" },
};
/** Most occurrences the cron posts for one series in one run, oldest first (a long gap cannot blow the CPU limit). */
export const MAX_CATCH_UP = 12;

export type Rule = { startDate: string; every: number; unit: RecurringUnit };

/** The date of occurrence `index` (0 is the start date). */
export function occurrenceDate(rule: Rule, index: number): string {
  if (rule.unit === "day") return addDays(rule.startDate, index * rule.every);
  if (rule.unit === "week") return addDays(rule.startDate, index * rule.every * 7);
  const [y, m, d] = rule.startDate.split("-").map(Number);
  const months = index * rule.every * (rule.unit === "year" ? 12 : 1);
  const first = new Date(Date.UTC(y ?? 2000, (m ?? 1) - 1 + months, 1));
  const monthStart = first.toISOString().slice(0, 10);
  const day = Math.min(d ?? 1, daysInMonth(monthStart));
  return `${monthStart.slice(0, 8)}${String(day).padStart(2, "0")}`;
}

/** The first occurrence on or after `date`: its index. Never before occurrence 0. */
export function firstIndexOnOrAfter(rule: Rule, date: string): number {
  if (date <= rule.startDate) return 0;
  // A close first guess, then step to the exact one (clamping makes month and year guesses off by at most one).
  const days = daysBetween(rule.startDate, date) - 1;
  const perStep = rule.unit === "day" ? rule.every : rule.unit === "week" ? rule.every * 7 : rule.unit === "month" ? rule.every * 30.4375 : rule.every * 365.25;
  let index = Math.max(0, Math.floor(days / perStep) - 1);
  // Past year 9999 an occurrence is not a date: stop there (the caller sees an index whose dueAt is null).
  while (occurrenceDate(rule, index) < date && isCalendarDate(occurrenceDate(rule, index))) index++;
  return index;
}

/** A YYYY-MM-DD that is a real calendar day with a four-digit year from 1900. */
export function isCalendarDate(value: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value) || value < "1900-01-01") return false;
  const parsed = new Date(`${value}T00:00:00Z`);
  return !Number.isNaN(parsed.getTime()) && parsed.toISOString().slice(0, 10) === value;
}

/** The date of occurrence `index`, or null when it falls after the series' end date or past year 9999 (the series ends). */
export function dueAt(rule: Rule, endDate: string | null, index: number): string | null {
  const date = occurrenceDate(rule, index);
  if (!isCalendarDate(date)) return null;
  return endDate !== null && date > endDate ? null : date;
}


/**
 * Why the cron stopped posting a series by itself: its account was deleted or archived, its category deleted, or a
 * post failed. A blocked series stays due for a tap; editing it, a successful tap or restoring its account clears it.
 */
export const RECURRING_BLOCKED = ["account", "category", "failed"] as const;
export type RecurringBlocked = (typeof RECURRING_BLOCKED)[number];

export type RecurringSeries = {
  id: string;
  type: TransactionType;
  amount: number;
  accountId: string;
  toAccountId: string | null;
  categoryId: string | null;
  payee: string | null;
  note: string | null;
  every: number;
  unit: RecurringUnit;
  startDate: string;
  endDate: string | null;
  /** The next date it is due, or null once it has ended. */
  nextDue: string | null;
  autoPost: boolean;
  paused: boolean;
  /** Set when the cron stopped posting it by itself (RECURRING_BLOCKED); null when fine. Optional for older clients. */
  blocked?: RecurringBlocked | null;
  createdAt: number;
  updatedAt: number;
};

/** "Every month", "Every 2 weeks". */
export function repeatLabel(every: number, unit: RecurringUnit): string {
  return every === 1 ? `Every ${UNIT_LABELS[unit].one}` : `Every ${every} ${UNIT_LABELS[unit].many}`;
}

/** How many series are due today or earlier, or within the next `days` days, counting at most `limit` (Home's "bills due soon"). */
export function billsDueSoon(items: readonly Pick<RecurringSeries, "nextDue" | "paused">[], today: string, days = 3, limit = 20): number {
  const last = addDays(today, days);
  const count = items.filter((s) => {
    const state = dueState(s, today);
    return (state === "due" || state === "upcoming") && s.nextDue !== null && s.nextDue <= last;
  }).length;
  return Math.min(count, limit);
}

/** Where a series stands today: overdue or due now (needs a tap or the cron), coming up, paused or ended. */
export function dueState(s: Pick<RecurringSeries, "nextDue" | "paused">, today: string): "ended" | "paused" | "due" | "upcoming" {
  if (s.nextDue === null) return "ended";
  if (s.paused) return "paused";
  return s.nextDue <= today ? "due" : "upcoming";
}
