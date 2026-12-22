import type { PlanSummary } from "@trace/shared/money-plan-schemas";
import type { Overview } from "@trace/shared/overview";
import { monthPace } from "@trace/shared/month-pace";
import { describe, expect, it } from "vitest";
import { paceChip, spentHero } from "./spent-hero";

const plan = (leftToSpend: number): PlanSummary => ({ leftToSpend, overBy: null, perDay: null, leftToday: null, daysLeft: 9, basis: "set", confidence: { level: "good", reasons: [], waitingCount: 0, waitingAmount: 0, unsorted: 0 }, wants: null, usesDailyLimit: false });
const overview = (spent: number, p: PlanSummary | null, today = "2026-12-22"): Overview => ({ today, month: { spent }, plan: p }) as unknown as Overview;

describe("paceChip", () => {
  it("says how far under or over the pace, with the direction", () => {
    expect(paceChip(monthPace("2026-12-18", 1_447_000, 1_153_000))).toEqual({ tone: "good", direction: "down", text: "₹627 under pace" });
    expect(paceChip(monthPace("2026-12-18", 1_700_000, 900_000))).toEqual({ tone: "warn", direction: "up", text: "₹1,903 over pace" });
  });
  it("is quiet on pace and silent for a zero month", () => {
    expect(paceChip(monthPace("2026-12-18", 1_509_677, 1_090_323))).toEqual({ tone: "quiet", text: "On pace" });
    expect(paceChip(monthPace("2026-12-18", 0, 0))).toBeNull();
  });
  it("words an over-plan month with no total without an amount", () => {
    expect(paceChip(monthPace("2026-12-18", 500_000, -500_000))?.text).toBe("Over pace");
  });
});

describe("spentHero", () => {
  it("with a plan: the figure, of the month's total, the chip and the tooltip", () => {
    const h = spentHero(overview(6_140_000, plan(3_060_000)));
    expect(h.planTotal).toBe(9_200_000);
    expect(h.of).toBe("of ₹92,000");
    expect(h.chip?.tone).toBe("good");
    expect(h.tooltip).toBe("Today, 22 Dec · ₹61,400 spent");
    expect(h.summary).toContain("Spent this month ₹61,400 of ₹92,000.");
  });
  it("without a plan: no total, no chip, an invite in the summary", () => {
    const h = spentHero(overview(6_140_000, null));
    expect(h).toMatchObject({ hasPlan: false, planTotal: null, of: null, chip: null });
    expect(h.summary).toContain("No plan yet");
  });
  it("has no total when spent and left do not add to anything", () => {
    expect(spentHero(overview(500_000, plan(-500_000))).planTotal).toBeNull();
  });
});
