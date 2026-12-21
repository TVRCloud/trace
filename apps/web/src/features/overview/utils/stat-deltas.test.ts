import { describe, expect, it } from "vitest";
import { netWorthTrend, savedLine, spentTrend } from "./stat-deltas";

const money = (p: number) => `₹${p / 100}`;

describe("spentTrend", () => {
  it("is down and says less when this month is behind last month", () => {
    expect(spentTrend({ spent: 100_000, previousSpent: 150_000 }, money)).toEqual({ direction: "down", text: "₹500 less than this time last month" });
  });
  it("is up and says more when spending is ahead", () => {
    expect(spentTrend({ spent: 150_000, previousSpent: 100_000 }, money)).toEqual({ direction: "up", text: "₹500 more than this time last month" });
  });
  it("is flat when equal, and says nothing spent when both are zero", () => {
    expect(spentTrend({ spent: 5000, previousSpent: 5000 }, money).direction).toBe("flat");
    expect(spentTrend({ spent: 0, previousSpent: 0 }, money)).toEqual({ direction: "flat", text: "Nothing spent yet this month" });
  });
});

describe("netWorthTrend", () => {
  it("sums the daily changes", () => {
    expect(netWorthTrend([{ delta: 100_000 }, { delta: -30_000 }], money)).toEqual({ direction: "up", text: "₹700 more than a month ago" });
    expect(netWorthTrend([{ delta: -40_000 }], money)).toEqual({ direction: "down", text: "₹400 less than a month ago" });
  });
  it("is flat with no change", () => {
    expect(netWorthTrend([], money)).toEqual({ direction: "flat", text: "No change in a month" });
    expect(netWorthTrend([{ delta: 500 }, { delta: -500 }], money).direction).toBe("flat");
  });
});

describe("savedLine", () => {
  it("says what is left to save, or that the target is reached", () => {
    expect(savedLine(0, 575_700, money)).toBe("₹5757 to save this month");
    expect(savedLine(575_700, 575_700, money)).toBe("Target reached");
    expect(savedLine(600_000, 575_700, money)).toBe("Target reached");
  });
});
