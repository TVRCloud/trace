import { addDays } from "@trace/shared/accounts";
import { type RecurringSeries, dueState, repeatLabel } from "@trace/shared/recurring";
import { dayLabel } from "@trace/shared/transactions";

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

/** "1 Jan", or "1 Jan 2027" in another year. */
export function shortDay(date: string, today: string): string {
  const [y, m, d] = date.split("-").map(Number);
  const base = `${d} ${MONTHS[(m ?? 1) - 1]}`;
  return y === Number(today.slice(0, 4)) ? base : `${base} ${y}`;
}

/** "Every month · next 1 Jan", "Every week · due today", or "Every month · ended". */
export function scheduleText(s: RecurringSeries, today: string): string {
  return scheduleParts(s, today).join(" · ");
}

/** `scheduleText` as two columns: how often ("Monthly") and when ("next 1 Jan", "due today", "ended"). */
export function scheduleParts(s: RecurringSeries, today: string): [string, string] {
  const repeat = repeatLabel(s.every, s.unit);
  if (s.nextDue === null) return [repeat, "ended"];
  if (s.nextDue < today) return [repeat, `was due ${shortDay(s.nextDue, today)}`];
  if (s.nextDue === today) return [repeat, "due today"];
  return [repeat, `next ${shortDay(s.nextDue, today)}`];
}

export const autoPostText = (s: Pick<RecurringSeries, "autoPost">) => (s.autoPost ? "Adds itself" : "Waits for you");

/** Up to `limit` series due today or earlier, or within the next `days` days (soonest first). */
export function dueThisWeek(items: readonly RecurringSeries[], today: string, days = 7, limit = 5): RecurringSeries[] {
  const last = addDays(today, days);
  return items
    .filter((s) => {
      const state = dueState(s, today);
      return (state === "due" || state === "upcoming") && s.nextDue !== null && s.nextDue <= last;
    })
    .sort((a, b) => (a.nextDue ?? "").localeCompare(b.nextDue ?? ""))
    .slice(0, limit);
}

/** The row's day word for a due series: "Today", "Tomorrow", "Yesterday" or a date. */
export function dueDayText(date: string, today: string): string {
  return date === addDays(today, 1) ? "Tomorrow" : dayLabel(date, today);
}
