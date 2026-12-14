import { describe, expect, it } from "vitest";
import type { Account } from "@trace/shared/accounts";
import { accountsFacts } from "./accounts-summary";

type CardOverrides = Partial<NonNullable<Account["card"]>>;

function account(over: Omit<Partial<Account>, "card"> & { card?: CardOverrides }): Account {
  const { card, ...rest } = over;
  return {
    id: crypto.randomUUID(),
    name: "A",
    type: "bank",
    openingBalance: 0,
    balance: 0,
    color: null,
    sortOrder: 0,
    archivedAt: null,
    createdAt: 0,
    updatedAt: 0,
    hasTransactions: false,
    card: card === undefined ? null : ({ creditLineId: "line", creditLimit: null, dueDay: null, ...card } as NonNullable<Account["card"]>),
    matchDigits: [],
    ...rest,
  };
}
const TODAY = "2026-12-14";

describe("accountsFacts", () => {
  it("counts money accounts and cards, leaving archived ones out", () => {
    const list = [account({}), account({ type: "cash" }), account({ archivedAt: 1 }), account({ type: "credit_card", card: {} })];
    expect(accountsFacts(list, TODAY)).toMatchObject({ moneyAccounts: 2, cards: 1 });
  });
  it("finds the soonest due date among cards that owe something", () => {
    const list = [
      account({ type: "credit_card", balance: -100, card: { creditLineId: "a", dueDay: 25 } }),
      account({ type: "credit_card", balance: -100, card: { creditLineId: "b", dueDay: 16 } }),
      account({ type: "credit_card", balance: 0, card: { creditLineId: "c", dueDay: 15 } }),
    ];
    expect(accountsFacts(list, TODAY).nextDueInDays).toBe(2);
  });
  it("has no due date when nothing is owed or no due day is set", () => {
    expect(accountsFacts([account({ type: "credit_card", balance: 0, card: { dueDay: 15 } })], TODAY).nextDueInDays).toBeNull();
    expect(accountsFacts([account({ type: "credit_card", balance: -100, card: { dueDay: null } })], TODAY).nextDueInDays).toBeNull();
  });
  it("gives the share of limits in use, once per credit line", () => {
    const list = [
      account({ type: "credit_card", balance: -2_500, card: { creditLineId: "x", creditLimit: 10_000 } }),
      account({ type: "credit_card", balance: -2_500, card: { creditLineId: "x" } }),
    ];
    expect(accountsFacts(list, TODAY).limitUsedPercent).toBe(50);
  });
  it("has no percent when no card has a limit", () => {
    expect(accountsFacts([account({ type: "credit_card", balance: -100, card: {} })], TODAY).limitUsedPercent).toBeNull();
  });
});
