import { describe, expect, it } from "vitest";
import { spendChart } from "./spend-chart";

describe("spendChart", () => {
  it("needs at least one day", () => {
    expect(spendChart([], 31, null, 600, 150)).toBeNull();
  });
  it("puts today partway along the month and higher than the start", () => {
    const c = spendChart([100, 0, 300, 100], 31, null, 600, 150)!;
    expect(c.last.x).toBeCloseTo((3 / 30) * 600);
    expect(c.line.startsWith("M 0 ")).toBe(true);
    expect(c.last.y).toBeCloseTo(150 * 0.12);
    expect(c.area.endsWith("Z")).toBe(true);
    expect(c.plan).toBeNull();
  });
  it("draws one day as a dot with no line", () => {
    const c = spendChart([500], 31, null, 600, 150)!;
    expect(c.line).toBe("");
    expect(c.last.x).toBe(0);
  });
  it("draws the plan as a straight even-pace line on the same scale", () => {
    const c = spendChart([100, 100], 10, 1000, 600, 150)!;
    expect(c.plan).toEqual({ x1: 0, y1: 150 - (100 / 1000) * (150 - 18), x2: 600, y2: 18 });
    // Spending is far below the plan, so today's point is near the baseline.
    expect(c.last.y).toBeGreaterThan(120);
  });
  it("scales to the spending when it passes the plan", () => {
    const c = spendChart([2000], 10, 1000, 600, 150)!;
    expect(c.last.y).toBeCloseTo(18);
    expect(c.plan!.y2).toBeGreaterThan(18);
  });
  it("labels 1, 8, 15, 22 and the last day, and drops a tick that crowds the end", () => {
    expect(spendChart([1], 31, null, 600, 150)!.ticks.map((t) => t.day)).toEqual([1, 8, 15, 22, 31]);
    expect(spendChart([1], 28, null, 600, 150)!.ticks.map((t) => t.day)).toEqual([1, 8, 15, 22, 28]);
    expect(spendChart([1], 30, null, 600, 150)!.ticks.at(-1)).toEqual({ day: 30, x: 600 });
  });
});
