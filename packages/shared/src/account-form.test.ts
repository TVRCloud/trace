import { describe, expect, it } from "vitest";
import type { Account } from "./accounts";
import { accountFormFrom, cardStartOwed, emptyAccountForm, fieldForIssue, switchBalanceMode, toCreateInput, toUpdateInput } from "./account-form";

const ID = "0195f3a0-0000-7000-8000-000000000000";

const card: Account = {
  id: ID,
  name: "HDFC Regalia",
  type: "credit_card",
  openingBalance: -250_000,
  balance: -250_000,
  color: "purple",
  sortOrder: 0,
  archivedAt: null,
  createdAt: 1,
  updatedAt: 1,
  hasTransactions: false,
  card: { network: "visa", nameOnCard: null, lastFour: "4242", creditLimit: 15_000_000, billDay: 5, dueDay: 25, creditLineId: "line-1", billTogether: false },
  matchDigits: [],
};

describe("toCreateInput", () => {
  it("stores what a card owes below zero", () => {
    const values = { ...emptyAccountForm("credit_card"), name: "Card", balance: "2,500", creditLimit: "150000", billDay: "5" };
    const result = toCreateInput(values, ID);
    expect(result.ok && result.input).toMatchObject({
      openingBalance: -250_000,
      card: { creditLimit: 15_000_000, billDay: 5, dueDay: null, lastFour: null },
      matchDigits: [],
    });
  });

  it("keeps digits for other accounts and drops card details", () => {
    const values = { ...emptyAccountForm("bank"), name: "SBI", balance: "-40", matchDigits: "1234, 5678" };
    const result = toCreateInput(values, ID);
    expect(result.ok && result.input).toMatchObject({ openingBalance: -4_000, card: null, matchDigits: ["1234", "5678"] });
  });

  it("puts each problem on its field", () => {
    const values = { ...emptyAccountForm("credit_card"), balance: "abc" };
    expect(toCreateInput(values, ID)).toEqual({ ok: false, errors: { balance: "Enter an amount, like 2500 or 2500.50." } });
    const named = { ...emptyAccountForm("credit_card"), lastFour: "12", billDay: "40" };
    const result = toCreateInput(named, ID);
    expect(result.ok ? null : result.errors).toEqual({
      name: "Give the account a name.",
      lastFour: "Use exactly 4 digits for the last digits, like 1234.",
      billDay: "The billing day is a day of the month, 1 to 31.",
    });
  });
});

describe("a card's starting figure typed as available credit", () => {
  const base = { ...emptyAccountForm("credit_card"), name: "Card", creditLimit: "30000", balanceMode: "available" as const };

  it("stores limit less available as owed", () => {
    const result = toCreateInput({ ...base, balance: "30000" }, ID);
    expect(result.ok && result.input.openingBalance).toBe(0);
    const owing = toCreateInput({ ...base, balance: "27,500" }, ID);
    expect(owing.ok && owing.input.openingBalance).toBe(-250_000);
    expect(cardStartOwed({ ...base, balance: "27500" })).toEqual({ owed: 250_000, limit: 3_000_000 });
  });

  it("needs the limit, and no more available than the limit", () => {
    const noLimit = toCreateInput({ ...base, creditLimit: "", balance: "100" }, ID);
    expect(noLimit.ok ? null : noLimit.errors.balance).toMatch(/credit limit/);
    const over = toCreateInput({ ...base, balance: "30001" }, ID);
    expect(over.ok ? null : over.errors.balance).toBe("Available credit can't be more than the credit limit.");
  });

  it("is not used on a shared limit", () => {
    const shared = toCreateInput({ ...base, balance: "100", shareLimitWith: ID }, ID);
    expect(shared.ok ? null : shared.errors.balance).toMatch(/shared limit/);
  });

  it("moves the amount across when switched", () => {
    const owed = { ...emptyAccountForm("credit_card"), creditLimit: "30000", balance: "2500" };
    const available = switchBalanceMode(owed, "available");
    expect(available).toMatchObject({ balanceMode: "available", balance: "27500" });
    expect(switchBalanceMode(available, "owed")).toMatchObject({ balanceMode: "owed", balance: "2500" });
    expect(switchBalanceMode({ ...owed, creditLimit: "" }, "available")).toMatchObject({ balanceMode: "available", balance: "2500" });
    expect(switchBalanceMode({ ...owed, balance: "" }, "available")).toMatchObject({ balance: "30000" });
    expect(cardStartOwed({ ...owed, balanceMode: "available", balance: "" })).toEqual({ error: "Enter the credit available on the card, like 27500." });
  });

  it("is ignored on accounts other than cards", () => {
    const bank = toCreateInput({ ...emptyAccountForm("bank"), name: "SBI", balance: "500", balanceMode: "available" }, ID);
    expect(bank.ok && bank.input.openingBalance).toBe(50_000);
  });

  it("edits a card's opening balance from available credit", () => {
    const values = { ...accountFormFrom(card, [card]), balanceMode: "available" as const, balance: "147500" };
    expect(toUpdateInput(values, card, [card])).toEqual({ ok: true, input: null });
    expect(toUpdateInput({ ...values, balance: "140000" }, card, [card])).toEqual({ ok: true, input: { openingBalance: -1_000_000 } });
  });
});

describe("toUpdateInput", () => {
  it("round-trips an account with no changes", () => {
    expect(toUpdateInput(accountFormFrom(card, [card]), card, [card])).toEqual({ ok: true, input: null });
  });

  it("sends only what changed", () => {
    const values = { ...accountFormFrom(card, [card]), name: "Regalia", balance: "3000" };
    expect(toUpdateInput(values, card, [card])).toEqual({ ok: true, input: { name: "Regalia", openingBalance: -300_000 } });
  });

  it("sends the whole card when a detail changes", () => {
    const values = { ...accountFormFrom(card, [card]), dueDay: "20" };
    const result = toUpdateInput(values, card, [card]);
    expect(result.ok && result.input).toEqual({
      card: { network: "visa", nameOnCard: null, lastFour: "4242", creditLimit: 15_000_000, billDay: 5, dueDay: 20, shareLimitWith: null, billTogether: false },
    });
  });
});

describe("institution", () => {
  it("is sent on create, null when not picked", () => {
    const base = { ...emptyAccountForm("bank"), name: "Savings" };
    const none = toCreateInput(base, ID);
    expect(none.ok && none.input.institution).toBeNull();
    const picked = toCreateInput({ ...base, institution: "hdfc" }, ID);
    expect(picked.ok && picked.input.institution).toBe("hdfc");
  });

  it("is sent on edit only when it changed, and never by a form that leaves it out", () => {
    const hdfc: Account = { ...card, institution: "hdfc" };
    expect(accountFormFrom(hdfc, [hdfc]).institution).toBe("hdfc");
    expect(toUpdateInput(accountFormFrom(hdfc, [hdfc]), hdfc, [hdfc])).toEqual({ ok: true, input: null });
    expect(toUpdateInput({ ...accountFormFrom(hdfc, [hdfc]), institution: null }, hdfc, [hdfc])).toEqual({ ok: true, input: { institution: null } });
    const { institution: _left, ...older } = accountFormFrom(hdfc, [hdfc]);
    expect(toUpdateInput(older, hdfc, [hdfc])).toEqual({ ok: true, input: null });
  });
});

describe("fieldForIssue", () => {
  it("maps API paths to fields", () => {
    expect(fieldForIssue("institution")).toBe("institution");
    expect(fieldForIssue("card.lastFour")).toBe("lastFour");
    expect(fieldForIssue("matchDigits.2")).toBe("matchDigits");
    expect(fieldForIssue("openingBalance")).toBe("balance");
    expect(fieldForIssue("id")).toBeNull();
  });
});

describe("sharing a limit", () => {
  const rupay: Account = { ...card, id: "0195f3a0-0000-7000-8000-000000000001", name: "RuPay", card: { ...card.card!, network: "rupay", lastFour: "9999", billTogether: true } };
  const all = [card, rupay];

  it("starts from the card that shares the line, and from nothing when none does", () => {
    expect(accountFormFrom(rupay, all)).toMatchObject({ shareLimitWith: card.id, billTogether: true });
    expect(accountFormFrom(card, [card])).toMatchObject({ shareLimitWith: "", billTogether: false });
  });

  it("sends the chosen card and the bill choice, and only asks for one bill while sharing", () => {
    const base = { ...emptyAccountForm("credit_card"), name: "RuPay", creditLimit: "30000" };
    const shared = toCreateInput({ ...base, shareLimitWith: card.id, billTogether: true }, ID);
    expect(shared.ok && shared.input.card).toMatchObject({ shareLimitWith: card.id, billTogether: true });
    const alone = toCreateInput({ ...base, shareLimitWith: "", billTogether: true }, ID);
    expect(alone.ok && alone.input.card).toMatchObject({ shareLimitWith: null, billTogether: false });
  });

  it("sends nothing for the card when no card field changed", () => {
    expect(toUpdateInput(accountFormFrom(rupay, all), rupay, all)).toEqual({ ok: true, input: null });
  });

  it("sends the whole card when the person moves it to another limit", () => {
    const moved = toUpdateInput({ ...accountFormFrom(rupay, all), shareLimitWith: "" }, rupay, all);
    expect(moved.ok && moved.input).toMatchObject({ card: { shareLimitWith: null, billTogether: false } });
  });
});
