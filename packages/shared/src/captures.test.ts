import { describe, expect, it } from "vitest";
import { type CaptureParsed, SYNC_BATCH_MAX, captureDecision, merchantKey, rereadCapturesSchema } from "./captures";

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

describe("rereadCapturesSchema", () => {
  const item = (captureId: string) => ({ captureId, parserVersion: 7, parse: money });
  const A = "0195f3a0-0000-7000-8000-00000000000a";
  const B = "0195f3a0-0000-7000-8000-00000000000b";

  it("takes 1 to SYNC_BATCH_MAX items with distinct capture ids", () => {
    expect(rereadCapturesSchema.safeParse({ items: [item(A), item(B)] }).success).toBe(true);
    expect(rereadCapturesSchema.safeParse({ items: [] }).success).toBe(false);
    const many = Array.from({ length: SYNC_BATCH_MAX + 1 }, (_, i) => item(`0195f3a0-0000-7000-8000-${String(i).padStart(12, "0")}`));
    expect(rereadCapturesSchema.safeParse({ items: many }).success).toBe(false);
  });

  it("refuses the same capture twice, pointing at the repeat", () => {
    const result = rereadCapturesSchema.safeParse({ items: [item(A), item(B), item(A)] });
    expect(result.success).toBe(false);
    expect(result.error?.issues[0]?.path).toEqual(["items", 2, "captureId"]);
  });

  it("refuses a version below 1 and a capture id that is not a uuid", () => {
    expect(rereadCapturesSchema.safeParse({ items: [{ ...item(A), parserVersion: 0 }] }).success).toBe(false);
    expect(rereadCapturesSchema.safeParse({ items: [item("not-an-id")] }).success).toBe(false);
  });
});
