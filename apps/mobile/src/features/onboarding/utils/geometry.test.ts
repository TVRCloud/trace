import { describe, expect, it } from "vitest";
import { arcPath, clamp01 } from "./geometry";

describe("clamp01", () => {
  it("keeps values in 0..1", () => {
    expect([clamp01(-1), clamp01(0.4), clamp01(2)]).toEqual([0, 0.4, 1]);
  });
});

describe("arcPath", () => {
  it("uses the large-arc flag only past half a turn", () => {
    expect(arcPath(0, 0, 10, 0, Math.PI / 2)).toContain(" 0 0 1 ");
    expect(arcPath(0, 0, 10, 0, Math.PI * 1.5)).toContain(" 0 1 1 ");
  });
});
