import { describe, expect, it } from "vitest";
import { paiseToRupees, rupeesToPaise } from "./money";

describe("money", () => {
  it("converts rupees to paise", () => {
    expect(rupeesToPaise(12.34)).toBe(1234);
    expect(rupeesToPaise(0.1 + 0.2)).toBe(30);
  });

  it("converts paise to rupees", () => {
    expect(paiseToRupees(1234)).toBe(12.34);
  });
});
