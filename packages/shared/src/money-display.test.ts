import { describe, expect, it } from "vitest";
import { balanceText, cardFigure, cardFigureText, signedAmount, signedMoney } from "./money-display";

describe("cardFigure", () => {
  it("shows a card's debt as a plain figure marked owed", () => {
    expect(cardFigure(-2_260_100, { whole: true })).toEqual({ amount: "₹22,601", state: "owed" });
    expect(cardFigureText(-2_260_100, { whole: true })).toBe("₹22,601 owed");
  });

  it("shows a paid-off card as ₹0, never −₹0, and keeps a balance under ₹0.50 unsettled", () => {
    expect(cardFigure(0, { whole: true })).toEqual({ amount: "₹0", state: "settled" });
    expect(cardFigure(-40, { whole: true })).toEqual({ amount: "₹0.40", state: "owed" });
    expect(cardFigure(40, { whole: true })).toEqual({ amount: "₹0.40", state: "in_credit" });
    expect(cardFigureText(-40, { whole: true })).toBe("₹0.40 owed");
    expect(cardFigureText(-0)).toBe("₹0.00");
  });

  it("marks a card paid beyond its bill as in credit", () => {
    expect(cardFigureText(50_000, { whole: true })).toBe("₹500 in credit");
  });
});

describe("signedMoney and balanceText", () => {
  it("keeps a bank balance as it is, minus only when below zero", () => {
    expect(signedMoney(5_182_000, { whole: true })).toBe("₹51,820");
    expect(signedMoney(-10_000, { whole: true })).toBe("−₹100");
  });

  it("reads a card by what it owes and anything else signed", () => {
    expect(balanceText({ type: "credit_card", balance: -20_000 }, { whole: true })).toBe("₹200 owed");
    expect(balanceText({ type: "bank", balance: -20_000 }, { whole: true })).toBe("−₹200");
  });
});

describe("signedAmount", () => {
  it("signs spending with the U+2212 minus and income with a plus", () => {
    expect(signedAmount("expense", 265_100)).toBe("−₹2,651.00");
    expect(signedAmount("income", 5_000_000)).toBe("+₹50,000.00");
  });

  it("leaves a transfer unsigned", () => {
    expect(signedAmount("transfer", 100)).toBe("₹1.00");
  });

  it("takes whole rupees and never signs a raw zero", () => {
    expect(signedAmount("expense", 25_000, { whole: true })).toBe("−₹250");
    expect(signedAmount("expense", 0)).toBe("₹0.00");
    expect(signedAmount("income", 0, { whole: true })).toBe("₹0");
    expect(signedAmount("income", 20, { whole: true })).toBe("+₹0.20");
  });
});
