import { describe, expect, it } from "vitest";
import type { TrendsPeriod } from "../api/trends-api";
import { CHART_HEIGHT, SLOT, chartMax, layoutBars } from "./trends-chart";

const period = (over: Partial<TrendsPeriod> = {}): TrendsPeriod => ({
  key: "2026-11",
  start: "2026-11-01",
  end: "2026-11-30",
  current: false,
  income: 100,
  refunds: 0,
  spent: { needs: 30, wants: 20, unsorted: 10 },
  saved: 10,
  savingsRate: 10,
  ...over,
});

describe("chartMax", () => {
  it("is the tallest of income and the stack", () => {
    expect(chartMax([period(), period({ income: 0, spent: { needs: 200, wants: 0, unsorted: 0 } })])).toBe(210);
    expect(chartMax([period()])).toBe(100);
  });
  it("is never zero", () => {
    expect(chartMax([period({ income: 0, spent: { needs: 0, wants: 0, unsorted: 0 }, saved: 0 })])).toBe(1);
    expect(chartMax([])).toBe(1);
  });
});

describe("layoutBars", () => {
  it("stacks needs, wants, not sorted, saved from the bottom, to scale", () => {
    const [bar] = layoutBars([period()]);
    expect(bar?.segments.map((s) => s.kind)).toEqual(["needs", "wants", "unsorted", "saved"]);
    expect(bar?.segments.map((s) => s.height)).toEqual([30, 20, 10, 10]);
    expect(bar?.segments[0]?.y).toBe(CHART_HEIGHT - 30);
    expect(bar?.top).toBe(CHART_HEIGHT - 70);
    expect(bar?.incomeY).toBe(0);
  });
  it("puts each bar in its own slot", () => {
    const bars = layoutBars([period(), period({ key: "2026-12" })]);
    expect(bars[1]!.x - bars[0]!.x).toBe(SLOT);
    expect(bars[0]!.x + bars[0]!.width).toBeLessThanOrEqual(SLOT);
  });
  it("draws no income tick without income and floors negative segments at zero", () => {
    const [bar] = layoutBars([period({ income: 0, spent: { needs: -5, wants: 20, unsorted: 0 } })]);
    expect(bar?.incomeY).toBeNull();
    expect(bar?.segments.map((s) => s.kind)).toEqual(["wants", "saved"]);
  });
  it("draws spent as one segment when the split is off", () => {
    const [bar] = layoutBars([period()], true);
    expect(bar?.segments.map((s) => s.kind)).toEqual(["spent", "saved"]);
    expect(bar?.segments[0]?.height).toBe(60);
  });
});
