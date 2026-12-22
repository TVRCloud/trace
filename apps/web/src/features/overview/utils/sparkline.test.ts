import { describe, expect, it } from "vitest";
import { netWorthMove, sparkline } from "./sparkline";

describe("sparkline", () => {
  it("needs two values", () => {
    expect(sparkline([5], 100, 50)).toBeNull();
    expect(sparkline([], 100, 50)).toBeNull();
  });
  it("ends at the right edge, high for a high last value", () => {
    const s = sparkline([1, 2, 4], 100, 50);
    expect(s?.last.x).toBe(100);
    expect(s?.last.y).toBeCloseTo(7.5);
    expect(s?.line.startsWith("M 0 ")).toBe(true);
  });
  it("draws a flat series as a flat line in the middle", () => {
    expect(sparkline([3, 3, 3], 100, 50)?.last.y).toBe(25);
  });
});

describe("netWorthMove", () => {
  it("is the sum of the changes and a percent of where it started", () => {
    expect(netWorthMove(1_000_000, [{ delta: 20_000 }, { delta: 30_000 }])).toEqual({ change: 50_000, percent: (50_000 / 950_000) * 100, direction: "up" });
  });
  it("has no percent from nothing, and reads flat with no change", () => {
    expect(netWorthMove(50, [{ delta: 50 }]).percent).toBeNull();
    expect(netWorthMove(100, []).direction).toBe("flat");
    expect(netWorthMove(100, [{ delta: -10 }]).direction).toBe("down");
  });
});
