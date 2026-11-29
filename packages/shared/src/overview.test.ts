import { describe, expect, it } from "vitest";
import { comparisonText, overviewStart, summarize, todayIn } from "./overview";

describe("summarize", () => {
  // Saturday 28 Nov 2026, week from Monday 23 Nov.
  const totals = [
    { date: "2026-11-23", spent: 100, income: 0 },
    { date: "2026-11-28", spent: 50, income: 1000 },
    { date: "2026-11-16", spent: 70, income: 0 }, // last Monday
    { date: "2026-11-22", spent: 999, income: 0 }, // last Sunday: after "by now", not counted
    { date: "2026-10-05", spent: 30, income: 0 },
    { date: "2026-10-29", spent: 500, income: 0 }, // after 28 Oct: not counted
  ];
  const s = summarize(totals, "2026-11-28", 1);

  it("adds up this week and compares with last week by now", () => {
    expect(s.week).toMatchObject({ from: "2026-11-23", spent: 150, income: 1000, previousSpent: 70 });
    expect(s.week.days).toHaveLength(7);
    expect(s.week.days.at(-1)).toEqual({ date: "2026-11-29", spent: 0, future: true });
  });

  it("adds up this month, compares with last month by now, and works out a usual day", () => {
    expect(s.month).toMatchObject({ from: "2026-11-01", spent: 1219, previousSpent: 30, usualDay: 44 });
    expect(s.month.days).toHaveLength(28);
  });

  it("asks for totals back to last month or last week", () => {
    expect(overviewStart("2026-11-28", 1)).toBe("2026-10-01");
    expect(overviewStart("2026-11-03", 1)).toBe("2026-10-01");
  });
});

describe("comparisonText", () => {
  const f = (p: number) => `₹${p}`;
  it("says more, less, same or nothing", () => {
    expect(comparisonText({ spent: 100, previousSpent: 300 }, "week", f)).toBe("₹200 less than by now last week");
    expect(comparisonText({ spent: 300, previousSpent: 100 }, "month", f)).toBe("₹200 more than by now last month");
    expect(comparisonText({ spent: 5, previousSpent: 5 }, "week", f)).toBe("Same as by now last week");
    expect(comparisonText({ spent: 0, previousSpent: 0 }, "week", f)).toBe("Nothing spent yet");
  });
});

describe("todayIn", () => {
  it("uses the time zone's calendar", () => {
    const at = new Date("2026-11-28T20:00:00Z");
    expect(todayIn("Asia/Kolkata", at)).toBe("2026-11-29");
    expect(todayIn("America/New_York", at)).toBe("2026-11-28");
  });
});
