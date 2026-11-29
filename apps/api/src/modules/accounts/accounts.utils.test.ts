import { describe, expect, it } from "vitest";
import { toAccount } from "./accounts.utils";

const row = {
  id: "a1",
  userId: "u1",
  name: "HDFC",
  type: "credit_card" as const,
  openingBalance: -1_000,
  color: null,
  icon: null,
  sortOrder: 0,
  archivedAt: null,
  createdAt: 1,
  updatedAt: 2,
  deletedAt: null,
};

describe("toAccount", () => {
  it("adds every transaction total to the opening balance", () => {
    const account = toAccount(
      row,
      [
        { id: "a1", delta: -500, n: 2 },
        { id: "a1", delta: 300, n: 1 },
        { id: "other", delta: 9_999, n: 4 },
        { id: null, delta: 50, n: 1 },
      ],
      [],
      [],
    );
    expect(account.balance).toBe(-1_200);
    expect(account.hasTransactions).toBe(true);
  });

  it("attaches the card and sorted digits that belong to it", () => {
    const card = {
      accountId: "a1", userId: "u1", network: "visa" as const, nameOnCard: null, lastFour: "4242",
      creditLimit: 100_000, billDay: 5, dueDay: 25, updatedAt: 1,
    };
    const account = toAccount(row, [], [card], [
      { accountId: "a1", userId: "u1", digits: "9999" },
      { accountId: "a1", userId: "u1", digits: "1111" },
      { accountId: "b2", userId: "u1", digits: "5555" },
    ]);
    expect(account.card).toEqual({ network: "visa", nameOnCard: null, lastFour: "4242", creditLimit: 100_000, billDay: 5, dueDay: 25 });
    expect(account.matchDigits).toEqual(["1111", "9999"]);
    expect(account.hasTransactions).toBe(false);
  });

  it("drops card details from accounts that aren't cards", () => {
    const card = {
      accountId: "a1", userId: "u1", network: null, nameOnCard: null, lastFour: null,
      creditLimit: null, billDay: null, dueDay: null, updatedAt: 1,
    };
    expect(toAccount({ ...row, type: "bank" }, [], [card], []).card).toBeNull();
  });
});
