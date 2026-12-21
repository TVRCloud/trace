import type { Overview } from "@trace/shared/overview";
import { describe, expect, it } from "vitest";
import { paceWords, planHeroSummary, weekCompareText, weekDirection, weekFooterText, weekHeroSummary } from "./hero-text";
import type { LeftTodayText } from "./left-today-text";
import { monthPace } from "./month-pace";

const week = (spent: number, previousSpent: number) => ({ spent, previousSpent }) as Overview["week"];
const text = (over: Partial<LeftTodayText> = {}): LeftTodayText => ({
  label: "Left to spend today",
  figure: "₹610",
  over: false,
  of: "of ₹1,000",
  month: { amount: "₹11,530", rest: "left this month" },
  daysToGo: "14 days to go",
  today: true,
  ...over,
});

describe("week comparison", () => {
  it("footer names last week", () => {
    expect(weekFooterText(week(154_000, 180_000))).toBe("₹260 less than last week");
    expect(weekFooterText(week(200_000, 180_000))).toBe("₹200 more than last week");
    expect(weekFooterText(week(1, 1))).toBe("Same as last week");
    expect(weekFooterText(week(0, 0))).toBe("Nothing spent yet");
  });
  it("no-plan line says this time last week", () => expect(weekCompareText(week(154_000, 180_000))).toBe("₹260 less than this time last week"));
  it("direction", () => {
    expect(weekDirection(week(1, 2))).toBe("less");
    expect(weekDirection(week(2, 1))).toBe("more");
    expect(weekDirection(week(1, 1))).toBeNull();
  });
});

describe("planHeroSummary", () => {
  const pace = monthPace("2026-12-18", 1_447_000, 1_153_000);
  it("reads today, month, days, pace and week", () => {
    expect(planHeroSummary(text(), pace, week(154_000, 180_000))).toBe(
      "₹610 left to spend today, of ₹1,000. ₹11,530 left this month. 14 days to go. Day 18 of 31: ₹627 under pace. This week ₹1,540, ₹260 less than last week.",
    );
  });
  it("says over in words", () => {
    expect(planHeroSummary(text({ figure: "₹240", over: true, of: null }), pace, week(1, 1))).toContain("₹240 over today's amount.");
  });
  it("names the label when today has no figure", () => {
    expect(planHeroSummary(text({ today: false, label: "Left to spend this month", figure: "₹9,400", month: null, of: null }), pace, week(0, 0))).toContain("Left to spend this month: ₹9,400.");
  });
});

describe("weekHeroSummary", () => {
  it("covers the week and the plan row", () => expect(weekHeroSummary(week(154_000, 180_000))).toBe("Spent this week ₹1,540. ₹260 less than this time last week. No plan yet: Plan your month shows what you can spend each day."));
  it("includes the daily amount line", () => expect(weekHeroSummary(week(154_000, 180_000), "Today: ₹610 left of ₹1,000")).toContain("less than this time last week. Today: ₹610 left of ₹1,000. No plan"));
});

describe("paceWords", () => {
  it("says under, over, on, and nothing for a zero month", () => {
    expect(paceWords(monthPace("2026-12-18", 1_447_000, 1_153_000))).toBe("₹627 under pace");
    expect(paceWords(monthPace("2026-12-18", 1_700_000, 900_000))).toBe("₹1,903 over pace");
    expect(paceWords(monthPace("2026-12-18", 1_509_677, 1_090_323))).toBe("on pace");
    expect(paceWords(monthPace("2026-12-18", 500_000, -500_000))).toBe("over pace");
    expect(paceWords(monthPace("2026-12-18", 0, 0))).toBeNull();
  });
});
