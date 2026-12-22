import type { Account } from "@trace/shared/accounts";
import { describe, expect, it } from "vitest";
import { accountMeta, accountSpokenLabel, groupAccounts, pickerBalance } from "./account-picker";

const base: Account = {
  id: "a",
  name: "Account",
  type: "bank",
  openingBalance: 0,
  balance: 0,
  color: null,
  institution: null,
  sortOrder: 0,
  archivedAt: null,
  createdAt: 0,
  updatedAt: 0,
  hasTransactions: false,
  card: null,
  matchDigits: [],
};
const card = (lastFour: string | null) => ({ network: null, nameOnCard: null, lastFour, creditLimit: null, billDay: null, dueDay: null, creditLineId: "l", billTogether: false });
const acc = (over: Partial<Account>): Account => ({ ...base, ...over });

describe("accountMeta", () => {
  it("joins the bank's short name and the card's last 4", () => {
    expect(accountMeta(acc({ type: "credit_card", institution: "hdfc", card: card("4321") }))).toBe("HDFC · •• 4321");
  });
  it("falls back to the first match digits for a bank account", () => {
    expect(accountMeta(acc({ institution: "sbi", matchDigits: ["9876"] }))).toBe("SBI · •• 9876");
  });
  it("leaves out missing parts and is empty when both are missing", () => {
    expect(accountMeta(acc({ matchDigits: ["1111"] }))).toBe("•• 1111");
    expect(accountMeta(acc({ institution: "axis" }))).toBe("Axis");
    expect(accountMeta(acc({}))).toBe("");
  });
});

describe("pickerBalance and the spoken label", () => {
  it("shows a card's debt as a positive amount and says it is owed", () => {
    const c = acc({ name: "Regalia", type: "credit_card", balance: -1200000, institution: "hdfc", card: card("4321") });
    expect(pickerBalance(c)).toBe("₹12,000 owed");
    expect(accountSpokenLabel(c)).toBe("Regalia, HDFC, ending 4321, ₹12,000 owed");
  });
  it("never shows a minus on a card in credit, and signs only a non-card below zero", () => {
    expect(pickerBalance(acc({ type: "credit_card", balance: 20_000, card: card("4321") }))).toBe("₹200 in credit");
    expect(pickerBalance(acc({ type: "credit_card", balance: -30, card: card("4321") }))).toBe("₹0.30 owed");
    expect(pickerBalance(acc({ type: "bank", balance: -20_000 }))).toBe("\u2212₹200");
  });
});

describe("groupAccounts", () => {
  const list = [
    acc({ id: "1", name: "Wallet", type: "wallet" }),
    acc({ id: "2", name: "Regalia", type: "credit_card", institution: "hdfc", card: card("4321") }),
    acc({ id: "3", name: "Salary", type: "bank", institution: "hdfc" }),
    acc({ id: "4", name: "Old", type: "bank", archivedAt: 1 }),
    acc({ id: "5", name: "Stocks", type: "investment" }),
    acc({ id: "6", name: "Savings", type: "savings" }),
  ];
  it("orders groups Bank accounts, Cards, Cash and wallets, Other, and hides archived accounts", () => {
    expect(groupAccounts(list).map((g) => [g.label, g.accounts.map((a) => a.id)])).toEqual([
      ["Bank accounts", ["3", "6"]],
      ["Cards", ["2"]],
      ["Cash and wallets", ["1"]],
      ["Other", ["5"]],
    ]);
  });
  it("searches by name, bank and digits, every word", () => {
    expect(groupAccounts(list, "hdfc").flatMap((g) => g.accounts.map((a) => a.id))).toEqual(["3", "2"]);
    expect(groupAccounts(list, "4321").flatMap((g) => g.accounts.map((a) => a.id))).toEqual(["2"]);
    expect(groupAccounts(list, "hdfc salary").flatMap((g) => g.accounts.map((a) => a.id))).toEqual(["3"]);
    expect(groupAccounts(list, "nothing")).toEqual([]);
  });
});
