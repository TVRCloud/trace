import { describe, expect, it } from "vitest";
import { matchAccount, matchRule } from "./captures.utils";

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
