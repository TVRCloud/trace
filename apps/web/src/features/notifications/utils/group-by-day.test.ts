import { describe, expect, it } from "vitest";
import { dayLabel, groupByDay } from "./group-by-day";

const IST = "Asia/Kolkata";
const LA = "America/Los_Angeles";
/** An instant from its wall-clock time in UTC. */
const utc = (y: number, m: number, d: number, h = 12) => Date.UTC(y, m - 1, d, h);

describe("dayLabel", () => {
  const now = utc(2026, 12, 14);
  it("says Today and Yesterday", () => {
    expect(dayLabel(utc(2026, 12, 14, 6), now, IST)).toBe("Today");
    expect(dayLabel(utc(2026, 12, 13, 6), now, IST)).toBe("Yesterday");
  });
  it("names older days, with the year only when it differs", () => {
    expect(dayLabel(utc(2026, 12, 10), now, IST)).not.toMatch(/2026/);
    expect(dayLabel(utc(2025, 12, 10), now, IST)).toMatch(/2025/);
  });
  it("counts the day in the given zone, not the device's", () => {
    // 20:00 UTC on the 13th is already the 14th in India, still the 13th in Los Angeles; "now" is 01:00 UTC on the 14th.
    const at = utc(2026, 12, 13, 20);
    const now = utc(2026, 12, 14, 1);
    expect(dayLabel(at, now, IST)).toBe("Today");
    expect(dayLabel(at, now, LA)).toBe("Today");
    // 02:00 UTC on the 13th is the 12th evening in Los Angeles, the 13th morning in India.
    expect(dayLabel(utc(2026, 12, 13, 2), utc(2026, 12, 13, 20), LA)).toBe("Yesterday");
    expect(dayLabel(utc(2026, 12, 13, 2), utc(2026, 12, 13, 12), IST)).toBe("Today");
  });
});

describe("groupByDay", () => {
  it("groups consecutive items of one day", () => {
    const now = utc(2026, 12, 14);
    const list = [{ createdAt: utc(2026, 12, 14, 10) }, { createdAt: utc(2026, 12, 14, 8) }, { createdAt: utc(2026, 12, 13) }];
    const groups = groupByDay(list, now, IST);
    expect(groups.map((g) => [g.label, g.items.length])).toEqual([["Today", 2], ["Yesterday", 1]]);
  });
  it("splits at midnight in the given zone", () => {
    const now = utc(2026, 12, 14, 12);
    // 19:00 and 17:00 UTC on the 13th: one day in Los Angeles, two in India (the 14th 00:30 and the 13th 22:30).
    const list = [{ createdAt: utc(2026, 12, 13, 19) }, { createdAt: utc(2026, 12, 13, 17) }];
    expect(groupByDay(list, now, LA)).toHaveLength(1);
    expect(groupByDay(list, now, IST)).toHaveLength(2);
  });
  it("is empty for no items", () => expect(groupByDay([], Date.now(), IST)).toEqual([]));
});
