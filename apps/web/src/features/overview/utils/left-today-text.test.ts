import type { PlanSummary } from "@trace/shared/money-plan-schemas";
import type { Overview } from "@trace/shared/overview";
import { describe, expect, it } from "vitest";
import { leftTodayText, todayLimitLine } from "./left-today-text";

const plan = (over: Partial<PlanSummary> = {}): PlanSummary => ({
  leftToSpend: 940_000,
  overBy: null,
  perDay: 99_000,
  leftToday: 61_000,
  daysLeft: 11,
  basis: "set",
  confidence: { level: "good", reasons: [], waitingCount: 0, waitingAmount: 0, unsorted: 0 },
  wants: null,
  usesDailyLimit: false,
  ...over,
});
const overview = (daily: { limit: number; spent: number; left: number } | null = null) => ({ limits: { daily, weekly: null } }) as unknown as Overview;

describe("leftTodayText", () => {
  it("quotes the plan's per-day figure as the day's amount", () => {
    expect(leftTodayText(overview(), plan())).toEqual({
      label: "Left to spend today",
      figure: "₹610",
      over: false,
      of: "of ₹990",
      month: { amount: "₹9,400", rest: "left this month" },
      daysToGo: "11 days to go",
      today: true,
    });
  });

  it("takes today and the amount from the person's own daily amount", () => {
    const t = leftTodayText(overview({ limit: 50_000, spent: 20_000, left: 30_000 }), plan({ usesDailyLimit: true }));
    expect(t.figure).toBe("₹300");
    expect(t.of).toBe("of ₹500");
  });

  it("is over today: the figure is how far past, no of, never a minus", () => {
    const t = leftTodayText(overview({ limit: 100_000, spent: 124_000, left: -24_000 }), plan({ usesDailyLimit: true }));
    expect(t).toMatchObject({ label: "Past today's amount", figure: "₹240", over: true, of: null, today: true });
  });

  it("is over the month with a today figure: the month line says more than planned", () => {
    const t = leftTodayText(overview(), plan({ leftToSpend: -230_000, overBy: 230_000 }));
    expect(t.month).toEqual({ amount: "₹2,300", rest: "more than planned this month" });
  });

  it("reads more than planned, not left this month, when over with no per-day figure", () => {
    const t = leftTodayText(overview(), plan({ leftToSpend: -230_000, overBy: 230_000, perDay: null, leftToday: null, daysLeft: 1 }));
    expect(t).toMatchObject({ label: "More than planned this month", figure: "₹2,300", today: false, month: null, daysToGo: "Next month starts tomorrow." });
  });

  it("says the month's figure when there is no per-day figure and it is not over", () => {
    expect(leftTodayText(overview(), plan({ leftToday: null, daysLeft: 1 }))).toMatchObject({ label: "Left to spend this month", figure: "₹9,400", month: null, daysToGo: "Last day" });
  });
});

describe("todayLimitLine", () => {
  it("is null without a daily amount", () => expect(todayLimitLine(null)).toBeNull());
  it("says what is left of it, or how far over", () => {
    expect(todayLimitLine({ limit: 100_000, spent: 39_000, left: 61_000 })).toBe("Today: ₹610 left of ₹1,000");
    expect(todayLimitLine({ limit: 100_000, spent: 120_000, left: -20_000 })).toBe("Today: ₹200 over ₹1,000");
  });
});
