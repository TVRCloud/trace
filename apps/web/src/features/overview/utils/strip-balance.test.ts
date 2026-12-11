import { describe, expect, it } from "vitest";
import { stripBalance } from "./strip-balance";

describe("stripBalance", () => {
  it("shows a card's debt as a plain figure marked owed", () => {
    expect(stripBalance({ type: "credit_card", balance: -2_260_100 })).toEqual({ amount: "₹22,601", note: "owed" });
  });
  it("shows a paid-off card as ₹0, never −₹0", () => {
    expect(stripBalance({ type: "credit_card", balance: 0 })).toEqual({ amount: "₹0", note: null });
    expect(stripBalance({ type: "credit_card", balance: -40 })).toEqual({ amount: "₹0", note: null });
  });
  it("marks a card paid beyond its bill as in credit", () => {
    expect(stripBalance({ type: "credit_card", balance: 50_000 })).toEqual({ amount: "₹500", note: "in credit" });
  });
  it("keeps a bank balance as it is, minus only when below zero", () => {
    expect(stripBalance({ type: "bank", balance: 5_182_000 }).amount).toBe("₹51,820");
    expect(stripBalance({ type: "bank", balance: -10_000 }).amount).toBe("-₹100");
  });
});
