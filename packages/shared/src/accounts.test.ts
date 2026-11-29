import { describe, expect, it } from "vitest";
import {
  type Account,
  accountOwes,
  accountSubtitle,
  cardUsage,
  createAccountSchema,
  netWorthOf,
  netWorthSeries,
  ordinalDay,
  parseMatchDigits,
  updateAccountSchema,
} from "./accounts";

const base = { type: "bank" as const, balance: 0, archivedAt: null, card: null, matchDigits: [] as string[] };

describe("accountOwes", () => {
  it("puts cards and negative balances under what you owe", () => {
    expect(accountOwes({ type: "credit_card", balance: 500 })).toBe(true);
    expect(accountOwes({ type: "bank", balance: -1 })).toBe(true);
    expect(accountOwes({ type: "cash", balance: 0 })).toBe(false);
  });
});

describe("accountSubtitle", () => {
  it("adds the card's last digits", () => {
    const card = { network: null, nameOnCard: null, lastFour: "4242", creditLimit: null, billDay: null, dueDay: null };
    expect(accountSubtitle({ ...base, type: "credit_card", card })).toBe("Credit card ending 4242");
  });

  it("falls back to the first match digits, then the type alone", () => {
    expect(accountSubtitle({ ...base, matchDigits: ["1111"] })).toBe("Bank account ending 1111");
    expect(accountSubtitle(base)).toBe("Bank account");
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
      id, name: "Cash", type: "cash", openingBalance: 0, color: null, card: null, matchDigits: [],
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
