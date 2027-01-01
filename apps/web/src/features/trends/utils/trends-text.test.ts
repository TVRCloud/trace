import { describe, expect, it } from "vitest";
import type { TrendsPeriod } from "@/lib/trends";
import { barLabel, categorySpentText, changeText, chartSummary, historyState, ordinal, periodRange, startDayNote, summaryLine, usualHeading, usualPeriods } from "./trends-text";

const period = (key: string, over: Partial<TrendsPeriod> = {}): TrendsPeriod => ({
  key,
  start: `${key}-01`,
  end: `${key}-28`,
  current: false,
  income: 9500000,
  refunds: 0,
  spent: { needs: 2000000, wants: 1000000, unsorted: 100000 },
  saved: 500000,
  savingsRate: 5,
  ...over,
});

describe("text", () => {
  it("ordinals", () => {
    expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 25].map(ordinal)).toEqual(["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "25th"]);
  });
  it("start day note only when not the 1st", () => {
    expect(startDayNote(1)).toBeNull();
    expect(startDayNote(25)).toBe("Months start on the 25th.");
  });
  it("period range", () => {
    expect(periodRange({ start: "2026-11-25", end: "2026-12-24" })).toBe("25 Nov – 24 Dec");
  });
  it("summary line", () => {
    expect(summaryLine(period("2026-12", { start: "2026-11-25", end: "2026-12-24" }))).toBe("25 Nov – 24 Dec · Received ₹95,000 · Spent ₹31,000 · Saved ₹5,000 (5%)");
    expect(summaryLine(period("2026-12", { income: 0, savingsRate: null }))).toBe("1 Dec – 28 Dec · Spent ₹31,000 · Saved ₹5,000");
  });
  it("saved below zero reads as money taken out", () => {
    expect(summaryLine(period("2026-11", { saved: -250000, savingsRate: -3 }))).toContain("Took out ₹2,500 from savings");
    expect(barLabel(period("2026-11", { saved: -250000 }), true)).toContain("took out ₹2,500 from savings");
  });
  it("chart summary", () => {
    const a = period("2026-07", { spent: { needs: 3800000, wants: 0, unsorted: 0 } });
    const b = period("2026-12", { current: true, spent: { needs: 4190000, wants: 0, unsorted: 0 } });
    expect(chartSummary([a, b], "2026-07-01")).toBe("Spent rose from ₹38,000 in Jul to ₹41,900 in Dec (so far).");
    expect(chartSummary([b, a], "2026-07-01")).toBe("Spent fell from ₹41,900 in Dec to ₹38,000 in Jul.");
    expect(chartSummary([], "2026-07-01")).toBe("No months to show yet.");
    // Months before the first payment are not months of nothing.
    const before = period("2026-06", { spent: { needs: 0, wants: 0, unsorted: 0 } });
    expect(chartSummary([before, b], "2026-12-03")).toBe("Spent ₹41,900 in Dec so far.");
    expect(chartSummary([before, a, b], "2026-07-15")).toBe("Spent rose from ₹38,000 in Jul to ₹41,900 in Dec (so far).");
  });
  it("bar label", () => {
    expect(barLabel(period("2026-12", { current: true }), false)).toBe("Dec, so far, needs ₹20,000, wants ₹10,000, not sorted ₹1,000, saved ₹5,000, received ₹95,000");
    expect(barLabel(period("2026-12"), true)).toBe("Dec, spent ₹31,000, saved ₹5,000, received ₹95,000");
  });
  it("change in words, no alarm", () => {
    expect(changeText(180000)).toBe("₹1,800 more than usual");
    expect(changeText(-60000)).toBe("₹600 less than usual");
    expect(changeText(0)).toBe("Same as usual");
    expect(categorySpentText(-20000)).toBe("−₹200 (refunds)");
    expect(categorySpentText(82000)).toBe("₹820");
  });
  it("usual heading", () => {
    expect(usualHeading(1)).toBe("Usual (1 month)");
    expect(usualHeading(5)).toBe("Usual (5 months)");
  });
});

describe("history", () => {
  const periods = [period("2026-09"), period("2026-10"), period("2026-11"), period("2026-12", { current: true })];
  it("counts full periods before the selected one, from the first transaction", () => {
    expect(usualPeriods({ periods, selected: "2026-12", firstDate: "2026-01-05" })).toBe(3);
    expect(usualPeriods({ periods, selected: "2026-12", firstDate: "2026-10-05" })).toBe(2);
    expect(usualPeriods({ periods, selected: "2026-09", firstDate: "2026-01-05" })).toBe(0);
    expect(usualPeriods({ periods, selected: "2026-12", firstDate: null })).toBe(0);
  });
  it("tells empty, one period and many", () => {
    expect(historyState({ periods, firstDate: null })).toBe("empty");
    expect(historyState({ periods, firstDate: "2026-12-02" })).toBe("one");
    expect(historyState({ periods, firstDate: "2026-10-02" })).toBe("many");
  });
});
