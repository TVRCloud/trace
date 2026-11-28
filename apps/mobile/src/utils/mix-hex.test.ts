import { describe, expect, it } from "vitest";
import { mixHex } from "./mix-hex";

describe("mixHex", () => {
  it("blends between two colours", () => {
    expect(mixHex("#000000", "#FFFFFF", 0.5)).toBe("#808080");
    expect(mixHex("#FF0000", "#0000FF", 0)).toBe("#FF0000");
    expect(mixHex("#FF0000", "#0000FF", 1)).toBe("#0000FF");
  });

  it("clamps the amount", () => {
    expect(mixHex("#102030", "#FFFFFF", 2)).toBe("#FFFFFF");
  });
});
