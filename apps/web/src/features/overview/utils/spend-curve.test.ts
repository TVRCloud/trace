import { describe, expect, it } from "vitest";
import { spendCurve } from "./spend-curve";

describe("spendCurve", () => {
  it("needs at least three days and some spending", () => {
    expect(spendCurve([{ spent: 5 }, { spent: 5 }], 600, 260)).toBeNull();
    expect(spendCurve([{ spent: 0 }, { spent: 0 }, { spent: 0 }], 600, 260)).toBeNull();
  });

  it("rises: the end point is at the right edge and higher than the start", () => {
    const curve = spendCurve([{ spent: 100 }, { spent: 0 }, { spent: 300 }, { spent: 100 }], 600, 260)!;
    expect(curve.last.x).toBe(600);
    expect(curve.line.startsWith("M 0 ")).toBe(true);
    const startY = Number(curve.line.split(" ")[2]);
    expect(curve.last.y).toBeLessThan(startY);
  });

  it("closes the area down to the baseline", () => {
    const curve = spendCurve([{ spent: 1 }, { spent: 1 }, { spent: 1 }], 600, 260)!;
    expect(curve.area.endsWith("L 600 260 L 0 260 Z") || curve.area.includes("L 600 260")).toBe(true);
    expect(curve.area.endsWith("Z")).toBe(true);
  });
});
