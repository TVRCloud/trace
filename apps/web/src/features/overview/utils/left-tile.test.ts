import type { PlanSummary } from "@trace/shared/money-plan-schemas";
import type { Overview } from "@trace/shared/overview";
import { describe, expect, it } from "vitest";
import { leftTile } from "./left-tile";

const overview = { limits: { daily: null, weekly: null } } as unknown as Overview;
const plan = (p: Partial<PlanSummary>): PlanSummary => ({ leftToSpend: 1_153_000, overBy: null, perDay: 185_000, leftToday: 124_000, daysLeft: 9, basis: "set", confidence: { level: "good", reasons: [], waitingCount: 0, waitingAmount: 0, unsorted: 0 }, wants: null, usesDailyLimit: false, ...p });

describe("leftTile", () => {
  it("shows today's figure, what it is of, and the share left", () => {
    expect(leftTile(overview, plan({}))).toEqual({ label: "Left today", figure: "₹1,240", note: "of ₹1,850 for today", percentLeft: 67 });
  });
  it("past today's amount has no share", () => {
    const t = leftTile(overview, plan({ leftToday: -20_000 }));
    expect(t.label).toBe("Past today's amount");
    expect(t.percentLeft).toBeNull();
  });
  it("without a per-day figure it shows the month", () => {
    const t = leftTile(overview, plan({ perDay: null, leftToday: null }));
    expect(t).toMatchObject({ label: "Left this month", figure: "₹11,530", percentLeft: null });
  });
  it("uses the person's own daily amount when set", () => {
    const own = { limits: { daily: { limit: 100_000, spent: 25_000, left: 75_000 }, weekly: null } } as unknown as Overview;
    expect(leftTile(own, plan({ usesDailyLimit: true })).percentLeft).toBe(75);
  });
});
