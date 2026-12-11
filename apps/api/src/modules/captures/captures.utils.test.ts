import { describe, expect, it } from "vitest";
import type { CaptureParsed } from "@trace/shared/captures";
import { isBetterRead, matchAccount, matchRule } from "./captures.utils";

describe("matchAccount", () => {
  const accounts = [
    { id: "hdfc", type: "bank", digits: ["1234"] },
    { id: "icici-card", type: "credit_card", digits: ["9876"] },
    { id: "sbi", type: "bank", digits: ["5555", "1876"] },
  ];

  it("finds the one account with those digits", () => {
    expect(matchAccount(accounts, "1234")).toBe("hdfc");
    expect(matchAccount(accounts, "0000")).toBeNull();
    expect(matchAccount(accounts, null)).toBeNull();
  });

  it("matches 3-digit masks by ending, but only when one account fits", () => {
    expect(matchAccount(accounts, "555")).toBe("sbi");
    expect(matchAccount(accounts, "876")).toBeNull();
  });
});

describe("matchRule", () => {
  it("uses the first rule contained in the merchant", () => {
    const rules = [{ match: "swiggy", categoryId: "food" }];
    expect(matchRule(rules, "SWIGGY INSTAMART")).toBe("food");
    expect(matchRule(rules, "Zomato")).toBeNull();
  });
});

describe("isBetterRead", () => {
  const read: CaptureParsed = {
    kind: "money", parserId: "hdfc", parserVersion: 7, confidence: 0.9, type: "expense", amount: 4000, currency: "INR",
    last4: "1234", instrument: "card", merchant: "SHOP", ref: null, bankName: "HDFC Bank", occurredAt: null, atm: false, cardPayment: false, balance: null,
  };
  const empty = { amount: null, type: null, confidence: 0.95 };

  it("takes a read that finds the amount and type the stored one lacked, whatever the confidence", () => {
    expect(isBetterRead(empty, { ...read, confidence: 0.5 })).toBe(true);
    expect(isBetterRead({ ...empty, amount: 4000 }, read)).toBe(true);
  });

  it("takes a more confident read, never an equal or less confident one", () => {
    const stored = { amount: 4000, type: "expense", confidence: 0.6 };
    expect(isBetterRead(stored, read)).toBe(true);
    expect(isBetterRead(stored, { ...read, confidence: 0.6 })).toBe(false);
    expect(isBetterRead(stored, { ...read, confidence: 0.5 })).toBe(false);
  });

  it("never takes a read that loses the amount, even a more confident one", () => {
    const stored = { amount: 4000, type: "expense", confidence: 0.3 };
    expect(isBetterRead(stored, { ...read, kind: "unknown", amount: null, type: null, confidence: 0.9 })).toBe(false);
    expect(isBetterRead(empty, { ...read, kind: "unknown", amount: null, type: null, confidence: 0.99 })).toBe(true);
  });
});
