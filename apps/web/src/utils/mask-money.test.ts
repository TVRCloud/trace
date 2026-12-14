import { formatMoney } from "@trace/shared/money";
import { describe, expect, it } from "vitest";
import { maskMoney } from "./mask-money";

describe("maskMoney", () => {
  it("hides an amount, whole or with paise, in any size", () => {
    expect(maskMoney(formatMoney(12_345_000, { whole: true }))).toBe("₹ ••••");
    expect(maskMoney(formatMoney(5050))).toBe("₹ ••••");
    expect(maskMoney(formatMoney(-25_000))).toBe("₹ ••••");
  });

  it("hides every amount in a sentence and keeps the words and counts", () => {
    expect(maskMoney("₹10,377 left in December, 18 days to go")).toBe("₹ •••• left in December, 18 days to go");
    expect(maskMoney("₹5,405 over the ₹6,835 planned")).toBe("₹ •••• over the ₹ •••• planned");
    expect(maskMoney("3 payments to review")).toBe("3 payments to review");
  });

  it("hides amounts in other currencies", () => {
    expect(maskMoney(formatMoney(123_400, { currency: "AED" }))).toBe("AED ••••");
    expect(maskMoney(formatMoney(123_400, { currency: "USD" }))).toBe("$ ••••");
  });

  it("leaves text without an amount alone", () => {
    expect(maskMoney("Today")).toBe("Today");
  });
});
