import { describe, expect, it } from "vitest";
import { currencySymbol, formatCompact, amountInputValue, formatMoney, paiseToRupees, parseAmount, rupeesToPaise, formatShown, formatWhole, shownLeft, wholeOrSmall } from "./money";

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

  it("keeps the paise of a non-zero amount under ₹0.50, with its sign", () => {
    expect(formatMoney(-20, { whole: true })).toBe("\u2212₹0.20");
    expect(formatMoney(49, { whole: true })).toBe("₹0.49");
    expect(formatMoney(0, { whole: true })).toBe("₹0");
  });

  it("never shows minus zero", () => {
    expect(formatMoney(-0, { whole: true })).toBe("₹0");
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
    expect(formatWhole(20)).toBe("₹0.20");
  });
});

describe("wholeOrSmall", () => {
  it("rounds half away from zero, but keeps the paise of a non-zero value under 50", () => {
    expect(wholeOrSmall(0)).toBe(0);
    expect(wholeOrSmall(40)).toBe(40);
    expect(wholeOrSmall(-20)).toBe(-20);
    expect(wholeOrSmall(49)).toBe(49);
    expect(wholeOrSmall(50)).toBe(100);
    expect(wholeOrSmall(-50)).toBe(-100);
    expect(wholeOrSmall(12_345_650)).toBe(12_345_700);
  });
});

describe("shownLeft and formatShown", () => {
  it("is the shown limit minus the shown spent, and the raw difference when those are equal", () => {
    expect(shownLeft(10_049, 40)).toBe(9_960);
    expect(shownLeft(10_040, 10_010)).toBe(30);
    expect(formatShown(9_960)).toBe("₹99.60");
    expect(formatShown(10_000)).toBe("₹100");
    expect(formatShown(-20)).toBe("−₹0.20");
  });
});

describe("currencySymbol", () => {
  it("is the symbol the app writes for a currency", () => {
    expect(currencySymbol("INR")).toBe("₹");
    expect(currencySymbol("USD")).toBe("$");
  });
});

describe("formatCompact", () => {
  it("shortens with the locale's units", () => {
    expect(formatCompact(95_000)).toBe("950");
    expect(formatCompact(150_000)).toBe("1.5K");
    expect(formatCompact(15_000_000)).toBe("1.5L");
    expect(formatCompact(1_200_000_000)).toBe("1.2Cr");
  });
  it("uses K, M and B for currencies other than INR", () => {
    expect(formatCompact(150_000, { currency: "USD" })).toBe("1.5K");
    expect(formatCompact(15_000_000, { currency: "USD" })).toBe("150K");
    expect(formatCompact(150_000_000, { currency: "EUR" })).toBe("1.5M");
    expect(formatCompact(1_200_000_000_00, { currency: "USD" })).toBe("1.2B");
  });
  it("can lead with the symbol and keeps the app's minus", () => {
    expect(formatCompact(3_860_000, { sign: true })).toBe("₹38.6K");
    expect(formatCompact(-3_860_000, { sign: true })).toBe("\u2212₹38.6K");
    expect(formatCompact(3_860_000, { sign: true, currency: "USD" })).toBe("$38.6K");
  });
});
