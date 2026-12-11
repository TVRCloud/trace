import { describe, expect, it } from "vitest";
import { accountsFailure, toAccount } from "./accounts.utils";

const row = {
  id: "a1",
  userId: "u1",
  name: "HDFC",
  type: "credit_card" as const,
  openingBalance: -1_000,
  color: null,
  institution: "hdfc" as const,
  icon: null,
  countsAsSavings: false,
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
      [],
    );
    expect(account.balance).toBe(-1_200);
    expect(account.hasTransactions).toBe(true);
    expect(account.institution).toBe("hdfc");
  });

  it("attaches the card and sorted digits that belong to it", () => {
    const card = {
      accountId: "a1", userId: "u1", network: "visa" as const, nameOnCard: null, lastFour: "4242",
      creditLineId: "l1", billTogether: false, billDay: 5, dueDay: 25, updatedAt: 1,
    };
    const line = { id: "l1", userId: "u1", creditLimit: 100_000, billDay: null, dueDay: null, createdAt: 1, updatedAt: 1 };
    const account = toAccount(row, [], [card], [
      { accountId: "a1", userId: "u1", digits: "9999" },
      { accountId: "a1", userId: "u1", digits: "1111" },
      { accountId: "b2", userId: "u1", digits: "5555" },
    ], [line]);
    expect(account.card).toEqual({ network: "visa", nameOnCard: null, lastFour: "4242", creditLimit: 100_000, billDay: 5, dueDay: 25, creditLineId: "l1", billTogether: false });
    expect(account.matchDigits).toEqual(["1111", "9999"]);
    expect(account.hasTransactions).toBe(false);
  });

  it("drops card details from accounts that aren't cards", () => {
    const card = {
      accountId: "a1", userId: "u1", network: null, nameOnCard: null, lastFour: null,
      creditLineId: "l1", billTogether: false, billDay: null, dueDay: null, updatedAt: 1,
    };
    expect(toAccount({ ...row, type: "bank" }, [], [card], [], []).card).toBeNull();
  });

  const shared = (together: boolean) => {
    const card = {
      accountId: "a1", userId: "u1", network: "rupay" as const, nameOnCard: null, lastFour: "9999",
      creditLineId: "l1", billTogether: together, billDay: together ? null : 7, dueDay: together ? null : 27, updatedAt: 1,
    };
    const line = { id: "l1", userId: "u1", creditLimit: 3_000_000, billDay: 5, dueDay: 25, createdAt: 1, updatedAt: 1 };
    return toAccount(row, [], [card], [], [line]).card;
  };

  it("takes the limit from the card's line, and the bill days from the line only on one bill", () => {
    expect(shared(false)).toMatchObject({ creditLimit: 3_000_000, billDay: 7, dueDay: 27, billTogether: false });
    expect(shared(true)).toMatchObject({ creditLimit: 3_000_000, billDay: 5, dueDay: 25, billTogether: true });
  });
});

describe("accountsFailure", () => {
  it("answers a bad share with 400 and the field it is about", () => {
    const { status, body } = accountsFailure("BAD_LINK");
    expect(status).toBe(400);
    expect(body).toMatchObject({ code: "VALIDATION_ERROR", issues: [{ path: "card.shareLimitWith" }] });
  });

  it("answers a card from another bank with 400 on the share field", () => {
    expect(accountsFailure("BANK_MISMATCH")).toEqual({
      status: 400,
      body: {
        code: "VALIDATION_ERROR",
        message: "Cards share a limit only with a card from the same bank.",
        issues: [{ path: "card.shareLimitWith", message: "Cards share a limit only with a card from the same bank." }],
      },
    });
  });

  it("keeps the other answers as they were", () => {
    expect(accountsFailure("NOT_FOUND")).toMatchObject({ status: 404, body: { code: "NOT_FOUND" } });
    expect(accountsFailure("HAS_TRANSACTIONS")).toMatchObject({ status: 409, body: { code: "IN_USE" } });
    expect(accountsFailure("LIMIT").body).not.toHaveProperty("issues");
  });
});
