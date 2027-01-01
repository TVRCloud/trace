import { formatCompact } from "@trace/shared/money";
import { describe, expect, it } from "vitest";
import { averageSpent, axisTicks, chartBars, monthYear, rangeText, tooltipAnchor, trackedSpending } from "./bars";

const month = (key: string, income: number, spent: number) => ({ key, income, spent: { needs: spent, wants: 0, unsorted: 0 } });

describe("axisTicks", () => {
  it("steps evenly from a round top down to zero", () => {
    expect(axisTicks(6_200_000)).toEqual([8_000_000, 6_000_000, 4_000_000, 2_000_000, 0]);
    expect(axisTicks(200_000)).toEqual([200_000, 100_000, 0]);
  });
  it("never labels a decimal, whatever the months add up to", () => {
    for (const max of [0, 1, 75_000, 150_000, 750_00, 740_000, 12_000_000, 33_333_333, 1_000_000_000]) {
      const ticks = axisTicks(max);
      expect(ticks[0]).toBeGreaterThanOrEqual(max);
      for (const t of ticks) {
        expect(t % 100).toBe(0);
        expect(formatCompact(t)).not.toContain(".");
      }
    }
  });
});

describe("chartBars", () => {
  const { bars, top, ticks } = chartBars([month("2026-10", 10_000_000, 4_000_000), month("2026-11", 10_000_000, 12_000_000), month("2026-12", 5_000_000, 2_000_000)]);
  it("scales every bar against the axis top, spent plus kept", () => {
    expect(top).toBe(20_000_000);
    expect(bars.map((b) => Math.round(b.heightPercent))).toEqual([50, 60, 25]);
  });
  it("splits a bar into the spent share and the kept share", () => {
    expect(bars[0]?.kept).toBe(6_000_000);
    expect(Math.round(bars[0]?.spentShare ?? 0)).toBe(40);
  });
  it("a month that spent more than came in has nothing kept and is all spending", () => {
    expect(bars[1]?.kept).toBe(0);
    expect(bars[1]?.spentShare).toBe(100);
  });
  it("gives the ticks from the top to zero", () => {
    expect(ticks).toEqual([20_000_000, 10_000_000, 0]);
  });
  it("an empty chart has flat bars", () => {
    expect(chartBars([month("2026-12", 0, 0)]).bars[0]?.heightPercent).toBe(0);
  });
});

describe("averageSpent", () => {
  it("averages the months shown", () => {
    expect(averageSpent([100, 300, 500])).toBe(300);
    expect(averageSpent([100, 200])).toBe(150);
  });
  it("is 0 without months", () => expect(averageSpent([])).toBe(0));
});

describe("trackedSpending", () => {
  const periods = [
    { ...month("2026-10", 0, 0), end: "2026-10-31" },
    { ...month("2026-11", 0, 0), end: "2026-11-30" },
    { ...month("2026-12", 0, 300), end: "2026-12-31" },
  ];
  it("counts from the month of the first payment, quiet months included", () => {
    expect(trackedSpending(periods, "2026-11-30")).toEqual([0, 300]);
    expect(trackedSpending(periods, "2026-12-04")).toEqual([300]);
    expect(trackedSpending(periods, null)).toEqual([]);
  });
});

describe("month labels", () => {
  it("writes the month and the range", () => {
    expect(monthYear("2026-12")).toBe("Dec 2026");
    expect(rangeText(["2026-07", "2026-08", "2026-12"])).toBe("Jul to Dec 2026");
    expect(rangeText(["2025-11", "2026-04"])).toBe("Nov 2025 to Apr 2026");
    expect(rangeText([])).toBe("");
  });
});

describe("tooltipAnchor", () => {
  it("keeps the first and last bar's tooltip inside the panel", () => {
    expect(tooltipAnchor(0, 6)).toBe("start");
    expect(tooltipAnchor(5, 6)).toBe("end");
    expect(tooltipAnchor(2, 6)).toBe("center");
    expect(tooltipAnchor(0, 1)).toBe("center");
  });
});
