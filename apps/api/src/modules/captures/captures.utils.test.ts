import { describe, expect, it } from "vitest";
import type { CaptureParsed } from "@trace/shared/captures";
import { findCrossChannelDuplicate, isBetterRead, matchAccount, matchRule, suggestCard } from "./captures.utils";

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

describe("suggestCard", () => {
  const accounts = [
    { id: "hdfc", type: "bank", digits: ["1234"] },
    { id: "icici-card", type: "credit_card", digits: ["9876"] },
    { id: "sbi-card", type: "credit_card", digits: ["4444"] },
    { id: "axis-card", type: "credit_card", digits: ["4444"] },
  ];

  it("suggests the one credit card with those digits", () => {
    expect(suggestCard(accounts, "9876")).toBe("icici-card");
    expect(suggestCard(accounts, "876")).toBe("icici-card");
  });

  it("never suggests a bank account, and gives up when cards tie or nothing matches", () => {
    expect(suggestCard(accounts, "1234")).toBeNull();
    expect(suggestCard(accounts, "4444")).toBeNull();
    expect(suggestCard(accounts, "0000")).toBeNull();
    expect(suggestCard(accounts, null)).toBeNull();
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

describe("findCrossChannelDuplicate", () => {
  const stored = { id: "a", channel: "sms", receivedAt: 1_000_000, type: "expense", amount: 500, last4: "1234", merchant: "Swiggy Order", ref: null, transactionId: "t1" };
  const parse = (over: Partial<CaptureParsed> = {}) =>
    ({ kind: "money", type: "expense", amount: 500, last4: "1234", merchant: "SWIGGY", ref: null, ...over }) as CaptureParsed;
  const arriving = (over: Partial<CaptureParsed> = {}, receivedAt = 1_060_000, channel = "notification") => ({ channel, receivedAt, parse: parse(over) });

  it("finds the other channel's copy, merchant matching either way round", () => {
    expect(findCrossChannelDuplicate([stored], arriving())?.id).toBe("a");
  });

  it("a missing merchant is not a wildcard; a short or partial name never joins two", () => {
    expect(findCrossChannelDuplicate([stored], arriving({ merchant: null }))).toBeNull();
    expect(findCrossChannelDuplicate([{ ...stored, merchant: null }], arriving())).toBeNull();
    expect(findCrossChannelDuplicate([{ ...stored, merchant: null }], arriving({ merchant: null }))).toBeNull();
    expect(findCrossChannelDuplicate([{ ...stored, merchant: "UPI" }], arriving({ merchant: "UPI Payment to Zomato" }))).toBeNull();
    expect(findCrossChannelDuplicate([{ ...stored, merchant: "Swigg" }], arriving({ merchant: "Swiggy" }))).toBeNull();
    // An equal reference joins them whatever the merchant says.
    expect(findCrossChannelDuplicate([{ ...stored, merchant: null, ref: "R1" }], arriving({ ref: "R1", merchant: null }))?.id).toBe("a");
  });

  it("is not a duplicate on the same channel, another amount, another day part or another merchant", () => {
    expect(findCrossChannelDuplicate([stored], arriving({}, 1_060_000, "sms"))).toBeNull();
    expect(findCrossChannelDuplicate([stored], arriving({ amount: 501 }))).toBeNull();
    expect(findCrossChannelDuplicate([stored], arriving({}, 1_000_000 + 11 * 60_000))).toBeNull();
    expect(findCrossChannelDuplicate([stored], arriving({ merchant: "ZOMATO" }))).toBeNull();
    expect(findCrossChannelDuplicate([stored], arriving({ last4: "9999" }))).toBeNull();
  });

  it("two different references are two payments; with no digits only an equal reference joins them", () => {
    expect(findCrossChannelDuplicate([{ ...stored, ref: "R1" }], arriving({ ref: "R2" }))).toBeNull();
    expect(findCrossChannelDuplicate([{ ...stored, last4: null }], arriving())).toBeNull();
    expect(findCrossChannelDuplicate([{ ...stored, last4: null, ref: "R1" }], arriving({ ref: "R1" }))?.id).toBe("a");
  });
});
