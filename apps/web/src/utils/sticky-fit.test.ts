import { describe, expect, it } from "vitest";
import { stickyFitTop } from "./sticky-fit";

describe("stickyFitTop", () => {
  it("uses the sticky offset once the panel is stuck", () => {
    expect(stickyFitTop(24, 24, 900)).toBe(24);
  });

  it("uses the offset when the end of the list pushes the panel up", () => {
    expect(stickyFitTop(-120, 24, 900)).toBe(24);
  });

  it("follows the panel while it sits lower, below the page header", () => {
    expect(stickyFitTop(180.4, 24, 900)).toBe(180);
  });

  it("never sizes from lower than half the window", () => {
    expect(stickyFitTop(700, 24, 900)).toBe(450);
  });
});
