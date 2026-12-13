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
  it("quotes the plan's per-day figure", () => {
    expect(leftTodayText(overview(), plan())).toMatchObject({ label: "Left to spend today", figure: "₹610", line: "₹9,400 left this month · about ₹990 a day for 11 days" });
  });

  it("takes today and the quoted amount from the person's own daily amount", () => {
    const t = leftTodayText(overview({ limit: 50_000, spent: 20_000, left: 30_000 }), plan({ usesDailyLimit: true }));
    expect(t.figure).toBe("₹300");
    expect(t.line).toBe("₹9,400 left this month · your ₹500 a day");
  });

  it("reads more than planned, not left this month, when over with no per-day figure", () => {
    const t = leftTodayText(overview(), plan({ leftToSpend: -230_000, overBy: 230_000, perDay: null, leftToday: null }));
    expect(t.label).toBe("More than planned this month");
    expect(t.figure).toBe("₹2,300");
  });

  it("says the month's figure when there is no per-day figure and it is not over", () => {
    expect(leftTodayText(overview(), plan({ leftToday: null }))).toMatchObject({ label: "Left to spend this month", figure: "₹9,400", line: null });
  });
});

describe("todayLimitLine", () => {
  it("is null without a daily amount", () => expect(todayLimitLine(null)).toBeNull());
  it("says what is left of it, or how far over", () => {
    expect(todayLimitLine({ limit: 100_000, spent: 39_000, left: 61_000 })).toBe("Today: ₹610 left of ₹1,000");
    expect(todayLimitLine({ limit: 100_000, spent: 120_000, left: -20_000 })).toBe("Today: ₹200 over ₹1,000");
  });
});
