import { todayIn } from "@trace/shared/dates";
import { dayLabel as dateLabel } from "@trace/shared/transactions";

/** The calendar day (YYYY-MM-DD) of an instant in a time zone: the person's settings zone, never the device's. */
const dayOf = (at: number, timeZone: string) => todayIn(timeZone, new Date(at));

/** "Today", "Yesterday", else "12 Dec" (with the year when it isn't this one), counting days in `timeZone`. */
export function dayLabel(at: number, now: number, timeZone: string): string {
  return dateLabel(dayOf(at, timeZone), dayOf(now, timeZone));
}

/** Splits a newest-first list into consecutive day groups (days in `timeZone`), each with its label. */
export function groupByDay<T extends { createdAt: number }>(items: readonly T[], now: number, timeZone: string): { label: string; items: T[] }[] {
  const groups: { key: string; label: string; items: T[] }[] = [];
  for (const item of items) {
    const key = dayOf(item.createdAt, timeZone);
    const last = groups[groups.length - 1];
    if (last && last.key === key) last.items.push(item);
    else groups.push({ key, label: dayLabel(item.createdAt, now, timeZone), items: [item] });
  }
  return groups.map(({ label, items: list }) => ({ label, items: list }));
}
