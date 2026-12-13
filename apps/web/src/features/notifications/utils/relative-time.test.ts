import { describe, expect, it } from "vitest";
import { relativeTime } from "./relative-time";

const now = new Date(2026, 11, 13, 12, 0, 0).getTime();
const ago = (ms: number) => now - ms;
const MIN = 60_000;
const HOUR = 60 * MIN;
const DAY = 24 * HOUR;

describe("relativeTime", () => {
  it("says just now under a minute, and for a clock a little ahead", () => {
    expect(relativeTime(ago(30_000), now)).toBe("Just now");
    expect(relativeTime(now + 5_000, now)).toBe("Just now");
  });
  it("counts minutes and hours", () => {
    expect(relativeTime(ago(5 * MIN), now)).toBe("5 min ago");
    expect(relativeTime(ago(3 * HOUR + 10 * MIN), now)).toBe("3 h ago");
  });
  it("says Yesterday for one day and counts days under a week", () => {
    expect(relativeTime(ago(DAY + HOUR), now)).toBe("Yesterday");
    expect(relativeTime(ago(4 * DAY), now)).toBe("4 days ago");
  });
  it("falls back to a date, with the year only when it is another one", () => {
    expect(relativeTime(new Date(2026, 10, 2, 9).getTime(), now)).toBe("2 Nov");
    expect(relativeTime(new Date(2025, 10, 2, 9).getTime(), now)).toBe("2 Nov 2025");
  });
});
