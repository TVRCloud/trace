import { describe, expect, it } from "vitest";
import { amountInputValue, formatMoney, paiseToRupees, parseAmount, rupeesToPaise, formatWhole } from "./money";

describe("money", () => {
  it("converts rupees to paise", () => {
    expect(rupeesToPaise(12.34)).toBe(1234);
    expect(rupeesToPaise(0.1 + 0.2)).toBe(30);
  });

  it("converts paise to rupees", () => {
    expect(paiseToRupees(1234)).toBe(12.34);
  });
});

describe("formatMoney", () => {
  it("uses Indian digit grouping with two decimals", () => {
    expect(formatMoney(12_345_050)).toBe("₹1,23,450.50");
  });

  it("shows negatives with the U+2212 minus sign, not a hyphen", () => {
    expect(formatMoney(-25_000)).toBe("\u2212₹250.00");
  });

  it("rounds half away from zero on both sides", () => {
    expect(formatMoney(50, { whole: true })).toBe("₹1");
    expect(formatMoney(-50, { whole: true })).toBe("\u2212₹1");
  });

  it("rounds to whole rupees for hero figures", () => {
    expect(formatMoney(12_345_050, { whole: true })).toBe("₹1,23,451");
  });

  it("never shows minus zero", () => {
    expect(formatMoney(-20, { whole: true })).toBe("₹0");
    expect(formatMoney(-0)).toBe("₹0.00");
  });
});

describe("parseAmount", () => {
  it("reads grouped amounts with a symbol", () => {
    expect(parseAmount("₹ 1,23,450.5")).toBe(12_345_050);
  });

  it("reads negatives", () => {
    expect(parseAmount("-40")).toBe(-4000);
    expect(parseAmount("\u2212₹40")).toBe(-4000);
  });

  it("rejects text and more than two decimals", () => {
    expect(parseAmount("abc")).toBeNull();
    expect(parseAmount("1.234")).toBeNull();
    expect(parseAmount("")).toBeNull();
  });
});

describe("amountInputValue", () => {
  it("drops trailing zero paise", () => {
    expect(amountInputValue(150_000)).toBe("1500");
    expect(amountInputValue(150_050)).toBe("1500.50");
    expect(amountInputValue(0)).toBe("");
  });
});

describe("formatWhole", () => {
  it("rounds to rupees, half away from zero", () => {
    expect(formatWhole(12_345_050)).toBe("₹1,23,451");
    expect(formatWhole(-50)).toBe("−₹1");
    expect(formatWhole(20)).toBe("₹0");
  });
});
