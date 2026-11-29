import { describe, expect, it } from "vitest";
import { type CaptureParsed, captureDecision, merchantKey } from "./captures";

const money: CaptureParsed = {
  kind: "money", parserId: "hdfc", parserVersion: 6, confidence: 0.9, type: "expense", amount: 25_000, currency: "INR",
  last4: "1234", instrument: "account", merchant: "SWIGGY", ref: null, bankName: "HDFC Bank", occurredAt: null, atm: false, cardPayment: false, balance: null,
};

describe("captureDecision", () => {
  it("creates confident rupee money messages", () => {
    expect(captureDecision(money)).toEqual({ create: true, reason: null });
  });

  it("holds the rest for Review with a reason", () => {
    expect(captureDecision({ ...money, confidence: 0.6 }).reason).toBe("low_confidence");
    expect(captureDecision({ ...money, cardPayment: true }).reason).toBe("card_payment");
    expect(captureDecision({ ...money, currency: "USD" }).reason).toBe("foreign_currency");
    expect(captureDecision({ ...money, kind: "unknown", amount: null }).reason).toBe("not_money");
  });
});

describe("merchantKey", () => {
  it("normalises case and spaces", () => {
    expect(merchantKey("  Swiggy   Instamart ")).toBe("swiggy instamart");
  });
});
