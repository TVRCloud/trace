import { describe, expect, it } from "vitest";
import subtitleGolden from "./account-subtitle-golden.json";
import { type Account, accountListSubtitle, accountOwes, accountSubtitle, belowZero, cardOwedShown, cardsOwedTotal, cardUsage, creditLines, lineBalances, ordinalDay, parseMatchDigits, shareableCards } from "./accounts";
import { netWorthOf, netWorthSeries } from "./net-worth";
import { createAccountSchema, updateAccountSchema } from "./accounts-schemas";

const base = { type: "bank" as const, balance: 0, archivedAt: null, card: null, matchDigits: [] as string[] };

describe("accountOwes", () => {
  it("puts cards and negative balances under what you owe", () => {
    expect(accountOwes({ type: "credit_card" })).toBe(true);
    expect(accountOwes({ type: "bank" })).toBe(false);
    expect(accountOwes({ type: "cash" })).toBe(false);
  });

  it("groups by type only: a bank account below zero stays in Money you have", () => {
    expect(accountOwes({ type: "bank" })).toBe(false);
    expect(belowZero({ type: "bank", balance: -91_900 })).toBe(true);
    expect(belowZero({ type: "bank", balance: 0 })).toBe(false);
    expect(belowZero({ type: "credit_card", balance: -500 })).toBe(false);
  });
});

describe("cardsOwedTotal", () => {
  it("sums what the card rows show as owed, cards in credit count 0, banks never", () => {
    const list = [
      { type: "credit_card" as const, balance: -26_250 },
      { type: "credit_card" as const, balance: -26_250 },
      { type: "credit_card" as const, balance: 1_219_000 },
      { type: "bank" as const, balance: -91_900 },
    ];
    // 262.50 shows as ₹263 on each row (half away from zero), so the total is 526, not the raw 525.
    expect(cardsOwedTotal(list)).toBe(52_600);
    expect(cardsOwedTotal([{ type: "credit_card", balance: 0 }])).toBe(0);
  });

  it("keeps the paise of a card owing under ₹0.50, so it never reads ₹0 owed", () => {
    expect(cardOwedShown(-40)).toBe(40);
    expect(cardOwedShown(40)).toBe(0);
    expect(cardsOwedTotal([{ type: "credit_card", balance: -40 }])).toBe(40);
  });
});

describe("accountListSubtitle", () => {
  it.each(subtitleGolden.cases)("$name", ({ account, expected }) => {
    const a = { ...base, ...account, type: account.type as Account["type"], matchDigits: account.matchDigits ?? [], card: account.lastFour ? { network: null, nameOnCard: null, lastFour: account.lastFour, creditLimit: null, billDay: null, dueDay: null, creditLineId: "l", billTogether: false } : null };
    expect(accountListSubtitle(a)).toBe(expected);
  });
});

describe("accountSubtitle", () => {
  it("adds the card's last digits", () => {
    const card = { network: null, nameOnCard: null, lastFour: "4242", creditLimit: null, billDay: null, dueDay: null, creditLineId: "l", billTogether: false };
    expect(accountSubtitle({ ...base, type: "credit_card", card })).toBe("Credit card ending 4242");
  });

  it("falls back to the first match digits, then the type alone", () => {
    expect(accountSubtitle({ ...base, matchDigits: ["1111"] })).toBe("Bank account ending 1111");
    expect(accountSubtitle(base)).toBe("Bank account");
  });
});

describe("netWorthOf shown figures", () => {
  it("adds up from each account's shown figure, not one rounding of the raw total", () => {
    const base = { archivedAt: null };
    const worth = netWorthOf([
      { ...base, type: "bank" as const, balance: 40 },
      { ...base, type: "bank" as const, balance: 40 },
      { ...base, type: "savings" as const, balance: 60 },
      { ...base, type: "credit_card" as const, balance: -30 },
    ]);
    expect(worth.parts).toEqual({ cash: 80, savings: 100, investments: 0, other: 0, owed: 30 });
    expect(worth.total).toBe(150);
  });
});

describe("netWorthOf", () => {
  it("splits own and owed (wallets count as cash) and skips archived accounts", () => {
    const accounts: Pick<Account, "type" | "balance" | "archivedAt">[] = [
      { type: "bank", balance: 10_000, archivedAt: null },
      { type: "savings", balance: 5_000, archivedAt: null },
      { type: "investment", balance: 2_000, archivedAt: null },
      { type: "wallet", balance: 300, archivedAt: null },
      { type: "credit_card", balance: -4_000, archivedAt: null },
      { type: "bank", balance: 99_999, archivedAt: 1 },
    ];
    const worth = netWorthOf(accounts);
    expect(worth.parts).toEqual({ cash: 10_300, savings: 5_000, investments: 2_000, other: 0, owed: 4_000 });
    expect(worth.total).toBe(13_300);
  });

  it("keeps an overdrawn bank account out of owed: it lowers cash, the total is unchanged", () => {
    const worth = netWorthOf([
      { type: "bank", balance: 10_000, archivedAt: null },
      { type: "bank", balance: -91_900, archivedAt: null },
      { type: "credit_card", balance: -4_000, archivedAt: null },
      { type: "credit_card", balance: 2_500, archivedAt: null },
    ]);
    expect(worth.owed).toBe(4_000);
    expect(worth.parts.cash).toBe(-81_900);
    expect(worth.total).toBe(10_000 - 91_900 - 4_000 + 2_500);
  });

  it("counts a card in credit as money you have", () => {
    expect(netWorthOf([{ type: "credit_card", balance: 700, archivedAt: null }]).total).toBe(700);
  });
});

describe("cardUsage", () => {
  it("grades use against the limit", () => {
    expect(cardUsage(-2_000, 10_000)).toMatchObject({ used: 2_000, available: 8_000, level: "low", over: false });
    expect(cardUsage(-5_000, 10_000).level).toBe("mid");
    expect(cardUsage(-12_000, 10_000)).toMatchObject({ level: "high", over: true, available: 0 });
  });

  it("treats a card in credit as unused", () => {
    expect(cardUsage(500, 10_000).used).toBe(0);
  });
});

describe("ordinalDay", () => {
  it("uses the right suffix", () => {
    expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 31].map(ordinalDay)).toEqual([
      "1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "23rd", "31st",
    ]);
  });
});

describe("parseMatchDigits", () => {
  it("splits on commas and spaces", () => {
    expect(parseMatchDigits(" 1234, 5678  9012,")).toEqual(["1234", "5678", "9012"]);
  });
});

describe("netWorthSeries", () => {
  it("walks back from today using each day's change", () => {
    const series = netWorthSeries(1_000, [{ date: "2026-11-27", delta: 200 }], "2026-11-25", "2026-11-28");
    expect(series).toEqual([
      { date: "2026-11-25", value: 800 },
      { date: "2026-11-26", value: 800 },
      { date: "2026-11-27", value: 1_000 },
      { date: "2026-11-28", value: 1_000 },
    ]);
  });
});

describe("account schemas", () => {
  const id = "0195f3a0-0000-7000-8000-000000000000";

  it("fills defaults on create", () => {
    expect(createAccountSchema.parse({ id, name: " Cash ", type: "cash" })).toEqual({
      id, name: "Cash", type: "cash", openingBalance: 0, color: null, institution: null, card: null, matchDigits: [],
    });
  });

  it("explains a bad name and bad digits", () => {
    const result = createAccountSchema.safeParse({ id, name: " ", type: "bank", matchDigits: ["12a4"] });
    expect(result.success).toBe(false);
    const messages = result.error?.issues.map((i) => i.message);
    expect(messages).toContain("Give the account a name.");
    expect(messages).toContain("Use exactly 4 digits for the last digits, like 1234.");
  });

  it("needs at least one change on update and never takes a type", () => {
    expect(updateAccountSchema.safeParse({}).success).toBe(false);
    expect(updateAccountSchema.parse({ type: "cash", archived: true })).toEqual({ archived: true });
  });
});

describe("creditLines", () => {
  const cardAccount = (id: string, line: string, balance: number, limit: number | null, extra: Partial<Account> = {}): Account => ({
    id,
    name: id,
    type: "credit_card",
    openingBalance: 0,
    balance,
    color: null,
    sortOrder: 0,
    archivedAt: null,
    createdAt: 1,
    updatedAt: 1,
    hasTransactions: true,
    card: { network: null, nameOnCard: null, lastFour: null, creditLimit: limit, billDay: null, dueDay: null, creditLineId: line, billTogether: false },
    matchDigits: [],
    ...extra,
  });

  it("counts two cards on one limit once: used is the sum of what they owe", () => {
    // A Mastercard and its RuPay variant share a 30,000 limit (3,000,000 paise).
    const lines = creditLines([cardAccount("mc", "L", -1_200_000, 3_000_000), cardAccount("rupay", "L", -800_000, 3_000_000)]);
    expect(lines).toHaveLength(1);
    expect(lines[0]).toMatchObject({ limit: 3_000_000, used: 2_000_000, available: 1_000_000, shared: true, over: false });
    expect(lines[0]!.cards.map((c) => c.id)).toEqual(["mc", "rupay"]);
  });

  it("treats a credit card saved without card details as a line of its own with no limit", () => {
    const bare = cardAccount("bare", "x", -568_900, null, { card: null });
    const lines = creditLines([bare, cardAccount("a", "A", -100, 1_000)]);
    expect(lines.map((l) => l.id)).toEqual(["bare", "A"]);
    expect(lines[0]).toMatchObject({ limit: null, balance: -568_900, used: 568_900, shared: false });
    expect(lines[0]!.cards.map((c) => c.id)).toEqual(["bare"]);
    expect([...lineBalances([bare]).keys()]).toEqual(["bare"]);
  });

  it("leaves an archived card without details out", () => {
    expect(creditLines([cardAccount("bare", "x", -5, null, { card: null, archivedAt: 3 })])).toEqual([]);
  });

  it("keeps cards with separate limits apart", () => {
    const lines = creditLines([cardAccount("a", "A", -100, 1_000), cardAccount("b", "B", -200, 5_000)]);
    expect(lines.map((l) => [l.id, l.used, l.available, l.shared])).toEqual([
      ["A", 100, 900, false],
      ["B", 200, 4_800, false],
    ]);
  });

  it("still counts what an archived card owes, but leaves a line with no live card out", () => {
    const lines = creditLines([
      cardAccount("open", "L", -300, 1_000),
      cardAccount("closed", "L", -200, 1_000, { archivedAt: 5 }),
      cardAccount("gone", "M", -999, 1_000, { archivedAt: 5 }),
    ]);
    expect(lines).toHaveLength(1);
    expect(lines[0]).toMatchObject({ used: 500, available: 500, shared: false });
  });

  it("flags a line that is over its limit, and ignores non-cards", () => {
    const lines = creditLines([cardAccount("a", "L", -1_500, 1_000), { ...cardAccount("b", "x", 0, null), type: "bank", card: null }]);
    expect(lines).toHaveLength(1);
    expect(lines[0]).toMatchObject({ over: true, available: 0, level: "high" });
  });

  it("has no limit to be over when none was entered", () => {
    expect(creditLines([cardAccount("a", "L", -500, null)])[0]).toMatchObject({ limit: null, over: false, available: 0 });
  });
});

describe("shareableCards", () => {
  it("lists the other live credit cards, never the card itself, banks or archived ones", () => {
    const card = (id: string, extra: object = {}) => ({ ...base, id, type: "credit_card" as const, card: null, ...extra }) as unknown as Account;
    const all = [card("a"), card("b"), card("c", { archivedAt: 9 }), { ...card("d"), type: "bank" as const }];
    expect(shareableCards(all, "a").map((x) => x.id)).toEqual(["b"]);
    expect(shareableCards(all, null).map((x) => x.id)).toEqual(["a", "b"]);
  });

  it("with a bank, keeps only cards of that bank or of no known bank", () => {
    const card = (id: string, institution: string | null) => ({ ...base, id, type: "credit_card" as const, institution }) as unknown as Account;
    const all = [card("h", "hdfc"), card("s", "sbi"), card("n", null)];
    expect(shareableCards(all, null, "hdfc").map((x) => x.id)).toEqual(["h", "n"]);
    expect(shareableCards(all, null, null).map((x) => x.id)).toEqual(["h", "s", "n"]);
  });
});

describe("institution on the account schemas", () => {
  const id = "0195f3a0-0000-7000-8000-000000000000";
  it("defaults to null on create and takes a known id", () => {
    expect(createAccountSchema.parse({ id, name: "HDFC", type: "bank" }).institution).toBeNull();
    expect(createAccountSchema.parse({ id, name: "HDFC", type: "bank", institution: "hdfc" }).institution).toBe("hdfc");
  });
  it("refuses an unknown id and lets an edit clear it", () => {
    expect(createAccountSchema.safeParse({ id, name: "X", type: "bank", institution: "nope" }).success).toBe(false);
    expect(updateAccountSchema.parse({ institution: null })).toEqual({ institution: null });
  });
});

describe("owed follows the credit line", () => {
  const card = (id: string, line: string, balance: number, archivedAt: number | null = null) => ({
    id,
    type: "credit_card" as const,
    balance,
    archivedAt,
    card: { creditLineId: line },
  });

  it("a bill paid from card A nets to 0 on the line: nothing owed, nothing in credit", () => {
    const list = [card("a", "L", 1_219_000), card("b", "L", -1_219_000)];
    expect(lineBalances(list).get("L")).toBe(0);
    expect(cardsOwedTotal(list)).toBe(0);
    const worth = netWorthOf(list);
    expect(worth.owed).toBe(0);
    expect(worth.parts.other).toBe(0);
    expect(worth.total).toBe(0);
  });

  it("partial netting leaves the rest owed, counted once", () => {
    const list = [card("a", "L", 500_000), card("b", "L", -1_219_000)];
    expect(cardsOwedTotal(list)).toBe(719_000);
    const worth = netWorthOf(list);
    expect(worth.owed).toBe(719_000);
    expect(worth.parts.other).toBe(0);
    expect(worth.total).toBe(-719_000);
  });

  it("a line in credit counts as other money", () => {
    const worth = netWorthOf([card("a", "L", 900), card("b", "L", -400)]);
    expect(worth).toMatchObject({ owed: 0, total: 500 });
    expect(worth.parts.other).toBe(500);
  });

  it("separate lines and cards with no line behave as before", () => {
    const list = [card("a", "A", 1_000), card("b", "B", -2_000), { type: "credit_card" as const, balance: -300, archivedAt: null }];
    expect(cardsOwedTotal(list)).toBe(2_300);
    const worth = netWorthOf(list);
    expect(worth).toMatchObject({ owed: 2_300, total: 1_000 - 2_000 - 300 });
    expect(worth.parts.other).toBe(1_000);
  });

  it("net worth ignores an archived card; creditLines adds it to the line balance (the money is still owed)", () => {
    expect(netWorthOf([card("a", "L", -500), card("b", "L", 300, 9)])).toMatchObject({ owed: 500, total: -500 });
    const full = (c: ReturnType<typeof card>) => ({ ...base, ...c, card: { network: null, nameOnCard: null, lastFour: null, creditLimit: 1_000, billDay: null, dueDay: null, billTogether: false, ...c.card } }) as unknown as Account;
    const line = creditLines([full(card("a", "L", -500)), full(card("b", "L", 300, 9))])[0];
    expect(line).toMatchObject({ balance: -200, used: 200, shared: false });
  });
});
