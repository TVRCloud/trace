import { addDays, daysBetween } from "@trace/shared/dates";

export const METER_SEGMENTS = 40;

export type Meter = { filled: number; lightFilled: number; over: boolean; percent: number; tone: "quiet" | "warn" | "bad" };

/** The weekly limit's segmented meter: how many of `segments` are filled (a started week never reads empty), the first fifth in the lighter ember, and the tone of the "N% used" chip. */
export function meter(spent: number, limit: number, segments = METER_SEGMENTS): Meter {
  const ratio = limit > 0 ? spent / limit : spent > 0 ? 1 : 0;
  const percent = Math.round(ratio * 100);
  const filled = spent <= 0 ? 0 : Math.min(segments, Math.max(1, Math.round(ratio * segments)));
  return { filled, lightFilled: Math.min(filled, Math.round(segments / 5)), over: ratio > 1, percent, tone: ratio > 1 ? "bad" : ratio >= 0.6 ? "warn" : "quiet" };
}

/** "Resets tomorrow", "Resets in 6 days": the week is 7 days from its first day. */
export function resetText(weekFrom: string, today: string): string {
  // daysBetween counts both ends, so the days still to go are one fewer.
  const days = daysBetween(today, addDays(weekFrom, 7)) - 1;
  return days <= 1 ? "Resets tomorrow" : `Resets in ${days} days`;
}
