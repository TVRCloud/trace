import { addMonths, daysInMonth } from "@trace/shared/dates";

/** Whole days from `today` (YYYY-MM-DD) until day-of-month `day` next comes round: 0 is today; a short month uses its last day. */
export function daysUntilDay(day: number, today: string): number {
  const at = (month: string) => `${month}-${String(Math.min(day, daysInMonth(`${month}-01`))).padStart(2, "0")}`;
  const month = today.slice(0, 7);
  const next = at(month) >= today ? at(month) : at(addMonths(month, 1));
  return Math.round((Date.parse(`${next}T00:00:00Z`) - Date.parse(`${today}T00:00:00Z`)) / 86_400_000);
}

/** "Due today", "Due tomorrow", "Due in 6 days": the next due date as words. */
export function dueIn(days: number): string {
  return days === 0 ? "Due today" : days === 1 ? "Due tomorrow" : `Due in ${days} days`;
}
