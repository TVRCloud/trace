import { todayIn } from "@trace/shared/dates";

const HOUR_MS = 3_600_000;

/**
 * Milliseconds until the next midnight in a time zone, capped at one hour so a day that is 23 or 25 hours long
 * (daylight saving) or a changed clock is picked up by the next check. Never below 1 second.
 */
export function msUntilNextDay(timeZone: string, now: Date): number {
  let parts: Intl.DateTimeFormatPart[];
  try {
    parts = new Intl.DateTimeFormat("en-GB", { timeZone, hour: "2-digit", minute: "2-digit", second: "2-digit", hourCycle: "h23" }).formatToParts(now);
  } catch {
    return HOUR_MS;
  }
  const at = (type: string) => Number(parts.find((p) => p.type === type)?.value ?? 0);
  const sinceMidnight = ((at("hour") * 60 + at("minute")) * 60 + at("second")) * 1000 + now.getMilliseconds();
  return Math.min(HOUR_MS, Math.max(1000, 24 * HOUR_MS - sinceMidnight + 50));
}

/** Today in the zone; a zone this browser can't read gives the fallback zone's day instead of an error. */
export function dayNow(timeZone: string, fallbackZone: string, now = new Date()): string {
  try {
    return todayIn(timeZone, now);
  } catch {
    return todayIn(fallbackZone, now);
  }
}
