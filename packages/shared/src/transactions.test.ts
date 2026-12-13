import { describe, expect, it } from "vitest";
import { applyKeypad, dayLabel, decodeCursor, encodeCursor, groupByDay, shortDate } from "./transactions";
import { createTransactionSchema } from "./transactions-schemas";

const A = "0195f3a0-0000-7000-8000-00000000000a";
const B = "0195f3a0-0000-7000-8000-00000000000b";
const C = "0195f3a0-0000-7000-8000-00000000000c";
const base = { id: "0195f3a0-0000-7000-8000-000000000001", amount: 25_000, accountId: A, occurredAt: 1, localDate: "2026-11-28" };

describe("createTransactionSchema", () => {
  it("needs a category for spending and drops a stray to-account", () => {
    expect(createTransactionSchema.safeParse({ ...base, type: "expense" }).error?.issues[0]?.message).toBe("Pick a category.");
    expect(createTransactionSchema.parse({ ...base, type: "expense", categoryId: C, toAccountId: B }).toAccountId).toBeNull();
  });

  it("needs two different accounts for a transfer and drops the category", () => {
    expect(createTransactionSchema.safeParse({ ...base, type: "transfer", toAccountId: A }).error?.issues[0]?.message).toBe(
      "Pick a different account to move money to.",
    );
    expect(createTransactionSchema.parse({ ...base, type: "transfer", toAccountId: B, categoryId: C }).categoryId).toBeNull();
  });

  it("rejects zero amounts", () => {
    expect(createTransactionSchema.safeParse({ ...base, type: "income", categoryId: C, amount: 0 }).success).toBe(false);
  });
});

describe("cursor", () => {
  it("round-trips and rejects junk", () => {
    const t = { localDate: "2026-11-28", occurredAt: 123, id: A };
    expect(decodeCursor(encodeCursor(t))).toEqual(t);
    expect(decodeCursor("nope")).toBeNull();
  });
});

describe("groupByDay", () => {
  it("groups in order with each day's net, ignoring transfers", () => {
    const rows = [
      { localDate: "2026-11-28", type: "expense" as const, amount: 300 },
      { localDate: "2026-11-28", type: "income" as const, amount: 1000 },
      { localDate: "2026-11-27", type: "transfer" as const, amount: 500 },
    ];
    expect(groupByDay(rows).map((g) => [g.date, g.net, g.items.length])).toEqual([
      ["2026-11-28", 700, 2],
      ["2026-11-27", 0, 1],
    ]);
  });
});

describe("labels", () => {
  it("names days", () => {
    expect(dayLabel("2026-11-28", "2026-11-28")).toBe("Today");
    expect(dayLabel("2026-11-27", "2026-11-28")).toBe("Yesterday");
    expect(dayLabel("2026-03-03", "2026-11-28")).toBe("3 March");
    expect(dayLabel("2025-03-03", "2026-11-28")).toBe("3 March 2025");
    expect(shortDate("2025-03-03", "2026-11-28")).toBe("3 Mar 2025");
  });
});

describe("applyKeypad", () => {
  it("builds amounts and refuses what can't be saved", () => {
    const type = (keys: string[]) => keys.reduce<string | null>((t, k) => (t === null ? null : applyKeypad(t, k)), "");
    expect(type(["2", "5", "0", ".", "5"])).toBe("250.5");
    expect(type([".", "5"])).toBe("0.5");
    expect(type(["0", "7"])).toBe("7");
    expect(applyKeypad("1.25", "3")).toBeNull();
    expect(applyKeypad("1.2", ".")).toBeNull();
    expect(applyKeypad("123456789", "1")).toBeNull();
    expect(applyKeypad("12", "back")).toBe("1");
  });
});
