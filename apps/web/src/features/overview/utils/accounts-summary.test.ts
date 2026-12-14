import type { Account } from "@trace/shared/accounts";
import { describe, expect, it } from "vitest";
import { accountsSummary } from "./accounts-summary";

const account = (over: Partial<Account>): Account => ({ id: "a", name: "A", type: "bank", balance: 0, archivedAt: null, ...over }) as Account;

describe("accountsSummary", () => {
  it("adds up money you have and what is owed on cards", () => {
    const s = accountsSummary([account({ balance: 1_000_000 }), account({ id: "b", type: "savings", balance: 500_000 }), account({ id: "c", type: "credit_card", balance: -200_000 }), account({ id: "d", balance: 9_000_000, archivedAt: 1 })]);
    expect(s.own).toBe(1_500_000);
    expect(s.owed).toBe(200_000);
  });
  it("has no credit available without a card limit", () => {
    expect(accountsSummary([account({ type: "credit_card", balance: -100 })]).available).toBeNull();
  });
});
