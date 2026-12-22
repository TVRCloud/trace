import { describe, expect, it } from "vitest";
import { percentChange, percentText } from "./percent";

describe("percentChange", () => {
  it("compares with the earlier figure", () => {
    expect(percentChange(110, 100)).toBeCloseTo(10);
    expect(percentChange(50, 100)).toBe(-50);
  });
  it("has nothing to say from zero", () => {
    expect(percentChange(5, 0)).toBeNull();
  });
});

describe("percentText", () => {
  it("rounds for a chip", () => {
    expect(percentText(12.44)).toBe("12%");
    expect(percentText(-2.7)).toBe("2.7%");
    expect(percentText(0.2)).toBe("<1%");
    expect(percentText(0)).toBe("0%");
  });
});
