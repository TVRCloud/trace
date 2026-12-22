import type { PlanSummary } from "@trace/shared/money-plan-schemas";
import type { Overview } from "@trace/shared/overview";
import { describe, expect, it } from "vitest";
import { homeSummary } from "./header-summary";

const plan = (p: Partial<PlanSummary> = {}): PlanSummary => ({ leftToSpend: 1_153_000, overBy: null, perDay: 185_000, leftToday: 124_000, daysLeft: 9, basis: "set", confidence: { level: "good", reasons: [], waitingCount: 0, waitingAmount: 0, unsorted: 0 }, wants: null, usesDailyLimit: false, ...p });
const overview = (p: PlanSummary | null, spent = 6_140_000): Overview => ({ today: "2026-12-22", month: { spent }, limits: { daily: null, weekly: null }, plan: p }) as unknown as Overview;
const same = (t: string) => t;
const dots = (t: string) => t.replace(/₹[\d,]+/g, "•••••");

describe("homeSummary", () => {
  it("says what is left today, then what waits in Review", () => {
    expect(homeSummary({ overview: overview(plan()), reviewCount: 4, mask: same })).toBe("₹1,240 left to spend today. 4 payments still need your check.");
  });
  it("uses the singular for one payment", () => {
    expect(homeSummary({ overview: overview(plan()), reviewCount: 1, mask: same })).toBe("₹1,240 left to spend today. 1 payment still needs your check.");
  });
  it("says past today's amount, and falls back to the month without a per-day figure", () => {
    expect(homeSummary({ overview: overview(plan({ leftToday: -20_000 })), reviewCount: 0, mask: same })).toBe("₹200 past today's amount.");
    expect(homeSummary({ overview: overview(plan({ leftToday: null, perDay: null })), reviewCount: 0, mask: same })).toBe("₹11,530 left to spend this month.");
    expect(homeSummary({ overview: overview(plan({ leftToday: null, perDay: null, leftToSpend: -50_000, overBy: 50_000 })), reviewCount: 0, mask: same })).toBe("₹500 more than planned this month.");
  });
  it("without a plan says what was spent this month", () => {
    expect(homeSummary({ overview: overview(null), reviewCount: 2, mask: same })).toBe("₹61,400 spent this month. 2 payments still need your check.");
    expect(homeSummary({ overview: overview(null, 0), reviewCount: 0, mask: same })).toBe("Nothing spent yet this month.");
  });
  it("masks every amount when hidden", () => {
    expect(homeSummary({ overview: overview(plan()), reviewCount: 0, mask: dots })).toBe("••••• left to spend today.");
  });
});
