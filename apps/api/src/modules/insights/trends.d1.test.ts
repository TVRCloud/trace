import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { meter, startD1 } from "../../test/d1-harness";
import { loadPlan } from "../plan/plan.service";
import { getTrends } from "./trends.service";

// Trends (ADR 0036 v2) against a real local D1: the current month's numbers equal the money plan's, other months and
// the usual come from the rollup, the person's own rows only, and the read budget.

let DB: D1Database;
let dispose: () => Promise<void>;
const U = "u1";
const OTHER_USER = "u2";
const uuid = (n: number) => `0195f3a0-0000-7000-8000-${String(n).padStart(12, "0")}`;
const [BANK, RD, CARD, WALLET, THEIR_BANK] = [uuid(1), uuid(2), uuid(3), uuid(4), uuid(5)];
const [RENT, FOOD, SNACKS, INVEST, OTHER, SALARY, THEIR_FOOD] = [uuid(11), uuid(12), uuid(13), uuid(14), uuid(15), uuid(16), uuid(17)];
/** 11:30 on 20 December 2026 in Kolkata. */
const NOW = Date.parse("2026-12-20T06:00:00Z");

let tx = 100;
const transaction = (user: string, type: string, amount: number, account: string, date: string, category: string | null, to: string | null = null, payee: string | null = null, deleted = false) =>
  DB.prepare(
    "insert into transactions (id, user_id, type, amount, account_id, to_account_id, category_id, occurred_at, local_date, payee, deleted_at, created_at, updated_at) values (?, ?, ?, ?, ?, ?, ?, 1, ?, ?, ?, 1, 1)",
  ).bind(uuid((tx += 1)), user, type, amount, account, to, category, date, payee, deleted ? 1 : null);

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  const category = (id: string, user: string, kind: string, name: string, bucket: string | null, parent: string | null = null) =>
    DB.prepare("insert into categories (id, user_id, kind, name, bucket, parent_id, created_at, updated_at) values (?, ?, ?, ?, ?, ?, 1, 1)").bind(id, user, kind, name, bucket, parent);
  const account = (id: string, user: string, type: string, savings: number) =>
    DB.prepare("insert into accounts (id, user_id, name, type, counts_as_savings, created_at, updated_at) values (?, ?, ?, ?, ?, 1, 1)").bind(id, user, type, type, savings);
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, 'u1', 'u1@example.com')").bind(U),
    DB.prepare("insert into user (id, name, email) values (?, 'u2', 'u2@example.com')").bind(OTHER_USER),
    DB.prepare("insert into user_settings (user_id, monthly_income, split_needs, split_wants, split_savings, updated_at) values (?, 8800000, 50, 30, 20, 1)").bind(U),
    DB.prepare("insert into user_settings (user_id, updated_at) values (?, 1)").bind(OTHER_USER),
    account(BANK, U, "bank", 0),
    account(RD, U, "savings", 1),
    account(CARD, U, "credit_card", 0),
    account(WALLET, U, "wallet", 0),
    account(THEIR_BANK, OTHER_USER, "bank", 0),
    category(RENT, U, "expense", "Rent", "need"),
    category(FOOD, U, "expense", "Food", "want"),
    category(SNACKS, U, "expense", "Snacks", null, FOOD),
    category(INVEST, U, "expense", "Investments", "savings"),
    category(OTHER, U, "expense", "Other", null),
    category(SALARY, U, "income", "Salary", null),
    category(THEIR_FOOD, OTHER_USER, "expense", "Food", "want"),
  ]);
  await DB.batch([
    transaction(U, "income", 6_000_000, BANK, "2026-08-15", SALARY),
    transaction(U, "expense", 100_000, BANK, "2026-09-10", FOOD, null, "Swiggy"),
    transaction(U, "expense", 150_000, BANK, "2026-10-10", FOOD, null, "Swiggy"),
    transaction(U, "income", 6_300_000, BANK, "2026-11-30", SALARY),
    transaction(U, "expense", 200_000, BANK, "2026-11-20", FOOD, null, "Swiggy"),
    transaction(U, "expense", 40_000, WALLET, "2026-11-21", SNACKS),
    transaction(U, "expense", 2_800_000, BANK, "2026-11-01", RENT),
    // December.
    transaction(U, "income", 8_800_000, BANK, "2026-12-01", SALARY),
    transaction(U, "expense", 2_800_000, BANK, "2026-12-01", RENT),
    transaction(U, "expense", 300_000, CARD, "2026-12-20", FOOD, null, "Swiggy"),
    transaction(U, "expense", 120_000, BANK, "2026-12-03", FOOD, null, " swiggy "),
    transaction(U, "expense", 20_000, WALLET, "2026-12-20", SNACKS, null, "Chai"),
    transaction(U, "expense", 500_000, BANK, "2026-12-05", INVEST),
    transaction(U, "expense", 450_000, RD, "2026-12-06", INVEST),
    transaction(U, "expense", 145_000, BANK, "2026-12-15", OTHER),
    transaction(U, "transfer", 700_000, BANK, "2026-12-02", null, RD),
    transaction(U, "transfer", 100_000, RD, "2026-12-09", null, BANK),
    transaction(U, "transfer", 1_000_000, BANK, "2026-12-15", null, CARD),
    transaction(U, "expense", 999_999, BANK, "2026-12-17", FOOD, null, "Gone", true),
    transaction(U, "expense", 777_777, BANK, "2027-01-01", FOOD),
    transaction(OTHER_USER, "expense", 10_000, THEIR_BANK, "2026-12-05", THEIR_FOOD, null, "Theirs"),
  ]);
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("GET /api/insights/trends", () => {
  it("shows the current month's numbers equal to the money plan's", async () => {
    const t = (await getTrends(DB, U, 6, undefined, NOW))!;
    const { plan } = await loadPlan(DB, U, { month: "2026-12", now: NOW, average: "never" });
    const dec = t.periods[5]!;
    expect(dec.key).toBe("2026-12");
    expect(dec.current).toBe(true);
    expect(dec.income).toBe(plan.income.cameIn);
    expect(dec.spent).toEqual({ needs: plan.spent.needs, wants: plan.spent.wants, unsorted: plan.spent.unsorted });
    expect(dec.saved).toBe(plan.savings.saved);
    // By hand: rent 2.8M; food and snacks 300k + 120k + 20k; other 145k; saved 700k in - 100k out + the SIP from the bank 500k (the SIP from the RD is a shuffle).
    expect(dec.spent).toEqual({ needs: 2_800_000, wants: 440_000, unsorted: 145_000 });
    expect(dec.saved).toBe(1_100_000);
    expect(dec.income).toBe(8_800_000);
  });

  it("returns six periods oldest first, the first transaction's date and no other person's rows", async () => {
    const t = (await getTrends(DB, U, 6, undefined, NOW))!;
    expect(t.periods.map((p) => p.key)).toEqual(["2026-07", "2026-08", "2026-09", "2026-10", "2026-11", "2026-12"]);
    expect(t.periods[1]?.income).toBe(6_000_000);
    expect(t.periods[4]).toMatchObject({ income: 6_300_000, spent: { needs: 2_800_000, wants: 240_000, unsorted: 0 }, saved: 0, current: false });
    expect(t.periods[4]?.daysLeft).toBeUndefined();
    expect(t.periods[5]).toMatchObject({ daysLeft: 12, savingsRate: null, refunds: 0 });
    expect(t.firstDate).toBe("2026-08-15");
    expect(t).toMatchObject({ monthStartsOn: 1, basis: "split", selected: "2026-12", calendarNote: null });
    expect(JSON.stringify(t)).not.toContain(THEIR_FOOD);
  });

  it("rolls subcategories into the parent and works the usual out from the first month on", async () => {
    const t = (await getTrends(DB, U, 6, undefined, NOW))!;
    const food = t.categories.find((c) => c.categoryId === FOOD)!;
    // Snacks count under Food. Months before the first transaction (Jul) are not in the usual; Aug to Nov: 0, 100k, 150k, 240k.
    expect(food.history).toEqual([0, 0, 100_000, 150_000, 240_000, 440_000]);
    expect(food).toMatchObject({ bucket: "want", spent: 440_000, average: Math.round(490_000 / 4), change: 440_000 - Math.round(490_000 / 4) });
    expect(t.categories.map((c) => c.categoryId)).toEqual([RENT, FOOD, OTHER]);
    expect(t.categories.find((c) => c.categoryId === INVEST)).toBeUndefined();
  });

  it("lists the top payees of the selected month, names joined across spacing and case", async () => {
    const t = (await getTrends(DB, U, 6, undefined, NOW))!;
    expect(t.payees).toEqual([
      { name: "Swiggy", count: 2, amount: 420_000 },
      { name: "Chai", count: 1, amount: 20_000 },
    ]);
    const nov = (await getTrends(DB, U, 6, "2026-11", NOW))!;
    expect(nov.selected).toBe("2026-11");
    expect(nov.payees).toEqual([{ name: "Swiggy", count: 1, amount: 200_000 }]);
    expect(nov.categories[0]).toMatchObject({ categoryId: RENT, spent: 2_800_000 });
  });

  it("answers null for a month that is not shown, and 12 months reach further back", async () => {
    expect(await getTrends(DB, U, 6, "2026-06", NOW)).toBeNull();
    expect(await getTrends(DB, U, 6, "2027-01", NOW)).toBeNull();
    const t = (await getTrends(DB, U, 12, "2026-01", NOW))!;
    expect(t.periods).toHaveLength(12);
    expect(t.periods[0]?.key).toBe("2026-01");
  });

  it("puts all spending in not sorted when the split is off", async () => {
    const t = (await getTrends(DB, OTHER_USER, 6, undefined, NOW))!;
    expect(t.basis).toBe("plain");
    expect(t.periods[5]?.spent).toEqual({ needs: 0, wants: 0, unsorted: 10_000 });
    expect(t.categories).toEqual([expect.objectContaining({ categoryId: THEIR_FOOD, bucket: null, spent: 10_000 })]);
  });

  it("reads a few hundred rows in one settings read and one batch", async () => {
    const m = meter(DB);
    await getTrends(m.DB, U, 12, undefined, NOW);
    console.info(`trends read: ${m.rowsRead} rows, ${m.statements} statements, ${m.queries} D1 queries`);
    expect(m.queries).toBe(2);
    expect(m.statements).toBe(7);
    expect(m.rowsRead).toBeLessThan(150);
  });

  it("a person with no transactions gets empty periods", async () => {
    await DB.prepare("insert into user (id, name, email) values ('u3', 'u3', 'u3@example.com')").run();
    const t = (await getTrends(DB, "u3", 6, undefined, NOW))!;
    expect(t.firstDate).toBeNull();
    expect(t.categories).toEqual([]);
    expect(t.payees).toEqual([]);
    expect(t.periods.every((p) => p.income === 0 && p.saved === 0)).toBe(true);
  });
});
