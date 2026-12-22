import { describe, expect, it } from "vitest";
import { morphDistance, morphProgress } from "./morph-progress";

describe("morphProgress", () => {
  it("is 0 at rest, 1 once pinned and linear between", () => {
    expect(morphProgress(0, 100)).toBe(0);
    expect(morphProgress(25, 100)).toBe(0.25);
    expect(morphProgress(100, 100)).toBe(1);
    expect(morphProgress(900, 100)).toBe(1);
  });
  it("clamps bounce overscroll to 0", () => {
    expect(morphProgress(-40, 100)).toBe(0);
  });
  it("counts as fully morphed when there is no distance", () => {
    expect(morphProgress(0, 0)).toBe(1);
    expect(morphProgress(10, Number.NaN)).toBe(1);
  });
});

describe("morphDistance", () => {
  it("is 4.5rem in px", () => {
    expect(morphDistance(16)).toBe(72);
    expect(morphDistance(20)).toBe(90);
  });
});
