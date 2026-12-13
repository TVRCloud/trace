import type { D1Database } from "@cloudflare/workers-types";
import { budgetLevel, monthTotals } from "@trace/shared/budgets";
import { createAccountSchema } from "@trace/shared/accounts-schemas";
import { SAVINGS_TYPE_MESSAGE, setBucketsSchema } from "@trace/shared/money-plan-schemas";
import { updateSettingsSchema } from "@trace/shared/settings-schemas";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { createDb } from "../../lib/db";
import { meter, startD1 } from "../../test/d1-harness";
import { createAccount, updateAccount } from "../accounts/accounts.service";
import { findAccount } from "../accounts/accounts.reads";
import { accountsFailure } from "../accounts/accounts.utils";
import { setBuckets } from "../categories/categories.buckets";
import { updateCategory } from "../categories/categories.service";
import { getWeeklyReview } from "../insights/insights.service";
import { getOverview } from "../overview/overview.service";
import { getSettings, updateSettings } from "../settings/settings.service";
import { planReads } from "./plan.reads";
import { loadPlan } from "./plan.service";

// The money plan (ADR 0036) against a real local D1 with every migration: the numbers on seeded data (savings
// transfers, card bills, SIP-like spending, captures waiting in Review), month boundaries in the person's time zone,
// the read budget, and the writes that feed it (settings, buckets, accounts).

let DB: D1Database;
let dispose: () => Promise<void>;
const U = "u1";
const LA = "u2";
const uuid = (n: number) => `0195f3a0-0000-7000-8000-${String(n).padStart(12, "0")}`;
const [BANK, RD, CARD, WALLET] = [uuid(1), uuid(2), uuid(3), uuid(4)];
const [RENT, GROCERIES, FOOD, SNACKS, INVEST, OTHER, SALARY, LA_FOOD, LA_BANK] = [uuid(11), uuid(12), uuid(13), uuid(14), uuid(15), uuid(16), uuid(17), uuid(18), uuid(19)];
/** 11:30 on 20 December 2026 in Kolkata. */
const NOW = Date.parse("2026-12-20T06:00:00Z");

let tx = 100;
const transaction = (user: string, type: string, amount: number, account: string, date: string, category: string | null, to: string | null = null, extra = "") =>
  DB.prepare(
    `insert into transactions (id, user_id, type, amount, account_id, to_account_id, category_id, occurred_at, local_date, created_at, updated_at${extra ? ", deleted_at" : ""})
     values (?, ?, ?, ?, ?, ?, ?, 1, ?, 1, 1${extra ? ", 1" : ""})`,
  ).bind(uuid((tx += 1)), user, type, amount, account, to, category, date);

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  const category = (id: string, user: string, kind: string, name: string, bucket: string | null, parent: string | null = null) =>
    DB.prepare("insert into categories (id, user_id, kind, name, bucket, parent_id, created_at, updated_at) values (?, ?, ?, ?, ?, ?, 1, 1)").bind(id, user, kind, name, bucket, parent);
  const account = (id: string, user: string, type: string, savings: number, opening = 0) =>
    DB.prepare("insert into accounts (id, user_id, name, type, counts_as_savings, opening_balance, created_at, updated_at) values (?, ?, ?, ?, ?, ?, 1, 1)").bind(id, user, type, type, savings, opening);
  const capture = (n: number, type: string, amount: number) =>
    DB.prepare(
      "insert into captures (id, user_id, channel, content_hash, received_at, local_date, parser_id, parser_version, confidence, type, amount, status, created_at, updated_at) values (?, ?, 'sms', ?, 1, '2026-12-19', 'p', 1, 0.5, ?, ?, 'pending', 1, 1)",
    ).bind(uuid(900 + n), U, `h${n}`, type, amount);
  const series = (n: number, type: string, amount: number, account: string, to: string | null, category: string | null, nextDue: string, paused = false) =>
    DB.prepare(
      "insert into recurring_series (id, user_id, type, amount, account_id, to_account_id, category_id, payee, unit, start_date, next_index, next_due, paused_at, created_at, updated_at) values (?, ?, ?, ?, ?, ?, ?, ?, 'month', ?, 11, ?, ?, 1, 1)",
    ).bind(uuid(800 + n), U, type, amount, account, to, category, `S${n}`, `2026-01-${nextDue.slice(8)}`, nextDue, paused ? 1 : null);
  const budget = (n: number, category: string, month: string, amount: number, rollover = 0) =>
    DB.prepare("insert into budgets (id, user_id, category_id, month, amount, rollover, created_at, updated_at) values (?, ?, ?, ?, ?, ?, 1, 1)").bind(uuid(700 + n), U, category, month, amount, rollover);
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, 'u1', 'u1@example.com')").bind(U),
    DB.prepare("insert into user (id, name, email) values (?, 'u2', 'u2@example.com')").bind(LA),
    DB.prepare("insert into user_settings (user_id, monthly_income, split_needs, split_wants, split_savings, updated_at) values (?, 8800000, 50, 30, 20, 1)").bind(U),
    DB.prepare("insert into user_settings (user_id, timezone, monthly_income, updated_at) values (?, 'America/Los_Angeles', 3100000, 1)").bind(LA),
    account(BANK, U, "bank", 0),
    account(RD, U, "savings", 1),
    account(CARD, U, "credit_card", 0, -2_000_000),
    account(WALLET, U, "wallet", 0),
    account(LA_BANK, LA, "bank", 0),
    DB.prepare("insert into credit_lines (id, user_id, due_day, created_at, updated_at) values ('line1', ?, 5, 1, 1)").bind(U),
    DB.prepare("insert into account_cards (account_id, user_id, credit_line_id, due_day, updated_at) values (?, ?, 'line1', 5, 1)").bind(CARD, U),
    category(RENT, U, "expense", "Rent", "need"),
    category(GROCERIES, U, "expense", "Groceries", "need"),
    category(FOOD, U, "expense", "Food", "want"),
    category(SNACKS, U, "expense", "Snacks", null, FOOD),
    category(INVEST, U, "expense", "Investments", "savings"),
    category(OTHER, U, "expense", "Other", null),
    category(SALARY, U, "income", "Salary", null),
    category(LA_FOOD, LA, "expense", "Food", "want"),
  ]);
  await DB.batch([
    // History: income for the 3-month average, Food last month for the rollover.
    transaction(U, "income", 6_000_000, BANK, "2026-08-15", SALARY),
    transaction(U, "income", 6_000_000, BANK, "2026-09-30", SALARY),
    transaction(U, "income", 6_000_000, BANK, "2026-10-31", SALARY),
    transaction(U, "income", 6_300_000, BANK, "2026-11-30", SALARY),
    transaction(U, "expense", 200_000, BANK, "2026-11-20", FOOD),
    // December.
    transaction(U, "income", 8_800_000, BANK, "2026-12-01", SALARY),
    transaction(U, "expense", 2_800_000, BANK, "2026-12-01", RENT),
    transaction(U, "expense", 600_000, BANK, "2026-12-16", GROCERIES),
    transaction(U, "expense", 300_000, CARD, "2026-12-20", FOOD),
    transaction(U, "expense", 20_000, WALLET, "2026-12-20", SNACKS),
    transaction(U, "expense", 500_000, BANK, "2026-12-05", INVEST),
    transaction(U, "expense", 145_000, BANK, "2026-12-15", OTHER),
    transaction(U, "transfer", 700_000, BANK, "2026-12-02", null, RD),
    transaction(U, "transfer", 1_000_000, BANK, "2026-12-15", null, CARD),
    transaction(U, "transfer", 50_000, BANK, "2026-12-16", null, WALLET),
    transaction(U, "expense", 999_999, BANK, "2026-12-17", FOOD, null, "deleted"),
    transaction(U, "expense", 777_777, BANK, "2027-01-01", FOOD),
    // The other person: in Los Angeles, it is still 31 December when Kolkata is in January.
    transaction(LA, "expense", 10_000, LA_BANK, "2026-12-31", LA_FOOD),
    transaction(LA, "expense", 20_000, LA_BANK, "2027-01-01", LA_FOOD),
  ]);
  await DB.batch([
    // A payment captured by SMS and still unreviewed is already a transaction, and counts.
    DB.prepare(
      "insert into transactions (id, user_id, type, amount, account_id, category_id, occurred_at, local_date, source, review_status, created_at, updated_at) values (?, ?, 'expense', 10000, ?, ?, 1, '2026-12-18', 'sms', 'unreviewed', 1, 1)",
    ).bind(uuid(600), U, CARD, FOOD),
    capture(1, "expense", 100_000),
    capture(2, "expense", 50_000),
    capture(3, "income", 30_000),
    series(1, "expense", 64_900, CARD, null, FOOD, "2026-12-25"),
    series(2, "transfer", 300_000, BANK, RD, null, "2026-12-28"),
    series(3, "expense", 999_000, BANK, null, RENT, "2026-12-26", true),
    series(4, "transfer", 400_000, BANK, CARD, null, "2026-12-29"),
    budget(1, GROCERIES, "2026-12", 800_000),
    budget(2, FOOD, "2026-12", 600_000, 1),
    budget(3, FOOD, "2026-11", 500_000, 1),
  ]);
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("GET /api/plan numbers", () => {
  it("works out the month from seeded data", async () => {
    const { plan } = await loadPlan(DB, U, { month: "2026-12", now: NOW, average: "always" });
    expect(plan.period).toEqual({ start: "2026-12-01", end: "2026-12-31", today: "2026-12-20", daysLeft: 12, partialFrom: null });
    expect(plan.income).toEqual({ plan: 8_800_000, basis: "set", cameIn: 8_800_000, average: 6_100_000 });
    // Snacks inherits Food's want; the unreviewed capture counts; the deleted row and January do not.
    expect(plan.spent).toEqual({ needs: 3_400_000, wants: 330_000, savings: 500_000, unsorted: 145_000, today: 320_000 });
    // Into RD (counts as savings) plus the Investments spend; the card bill and the move to the wallet are ignored.
    expect(plan.savings).toEqual({ target: 1_760_000, saved: 1_200_000, scheduled: 300_000, setAside: 1_760_000 });
    // The paused series and the recurring card payment are not bills.
    expect(plan.bills).toEqual({ total: 64_900, items: [{ seriesId: uuid(801), payee: "S1", amount: 64_900, date: "2026-12-25", categoryId: FOOD, bucket: "want" }] });
    expect(plan.keptForBudgets).toEqual({ total: 200_000, items: [{ categoryId: GROCERIES, amount: 200_000 }] });
    expect(plan.leftToSpend).toBe(2_900_100);
    expect(plan.perDay).toBe(268_341);
    expect(plan.leftToday).toBe(-51_659);
    expect(plan.cards).toEqual([{ creditLineId: "line1", name: "credit_card", owed: 1_310_000, dueDate: "2027-01-05" }]);
    expect(plan.confidence).toEqual({ level: "rough", reasons: ["waiting", "unsorted"], waitingCount: 3, waitingAmount: 150_000, unsorted: 145_000 });
    expect(plan.split?.wants).toMatchObject({ target: 2_640_000, spent: 330_000, inBudgets: 900_000, billsDue: 64_900 });
    // Budgets as GET /api/budgets gives them: Food carries last month's 3,000 left over.
    const food = plan.budgets.budgets.find((b) => b.categoryId === FOOD);
    expect(food).toMatchObject({ carried: 300_000, limit: 900_000, spent: 310_000 });
  });

  it("reads it in one batch of 11 statements, without scanning a table", async () => {
    const m = meter(DB);
    await loadPlan(m.DB, U, { month: "2026-12", now: NOW, average: "always" });
    expect(m.queries).toBe(1);
    expect(m.statements).toBe(11);
    expect(m.rowsRead).toBeLessThan(150);
    // Overview and the weekly review skip the 3 months before when take-home pay is set.
    const always = m.rowsRead;
    m.reset();
    await loadPlan(m.DB, U, { month: "2026-12", now: NOW, average: "never" });
    expect(m.rowsRead).toBeLessThan(always);
    for (const statement of Object.values(planReads(createDb(DB), U, "2026-12", { average: "always" }))) {
      const { sql, params } = statement.toSQL();
      const plan = (await DB.prepare(`explain query plan ${sql}`).bind(...params).all<{ detail: string }>()).results.map((r) => r.detail);
      expect(plan.filter((d) => /^SCAN (?!CONSTANT)/.test(d))).toEqual([]);
    }
  });

  it("uses the person's time zone for the current month", async () => {
    const newYearUtc = Date.parse("2027-01-01T05:00:00Z");
    const m = meter(DB);
    const { plan } = await loadPlan(m.DB, LA, { now: newYearUtc, average: "always" });
    expect(plan.month).toBe("2026-12");
    expect(plan.period.today).toBe("2026-12-31");
    expect(plan.period.daysLeft).toBe(1);
    expect(plan.spent.wants).toBe(10_000);
    expect(plan.spent.today).toBe(10_000);
    // The guess (Kolkata's January) was wrong for Los Angeles, so it read once more; then the ADR 0035 budget fill
    // checks the empty month (one read).
    expect(m.queries).toBe(3);
    const kolkata = await loadPlan(DB, U, { now: newYearUtc, average: "always" });
    expect(kolkata.plan.month).toBe("2027-01");
  });

  it("feeds Overview's plan and budgets, and the weekly review's split line", async () => {
    const m = meter(DB);
    const overview = await getOverview(m.DB, U, NOW);
    expect(overview.plan).toMatchObject({ leftToSpend: 2_900_100, perDay: 268_341, daysLeft: 12, basis: "set", wants: { target: 2_640_000, spent: 330_000 }, usesDailyLimit: false });
    expect(overview.budgets).toEqual({ count: 2, limit: 1_700_000, spent: 910_000 });
    // Settings, the days, the latest 3, the plan batch (with budgets and spending by category), review counts, plus
    // Home's accounts (one batch) and bills, read in parallel.
    expect(m.queries).toBe(7);
    expect(overview.accounts.length).toBeGreaterThan(0);
    expect(overview.accounts.every((a) => typeof a.balance === "number")).toBe(true);
    expect(overview.weekStartsOn).toBe(1);
    expect(typeof overview.billsDue).toBe("number");
    const review = await getWeeklyReview(DB, U, "2026-12-16", NOW);
    expect(review?.split).toEqual({ needs: 600_000, wants: 330_000, wantsShare: 4, planWants: 30 });
  });

  it("Overview and the weekly review agree on the budgets, each with its own warning level", async () => {
    const setAlert = (category: string, percent: number) =>
      DB.prepare("update budgets set alert_percent = ? where category_id = ? and month = '2026-12'").bind(percent, category).run();
    try {
      // Food is at about a third of its limit: near only when its own level is low; Groceries never.
      await setAlert(FOOD, 30);
      await setAlert(GROCERIES, 100);
      const { plan } = await loadPlan(DB, U, { month: "2026-12", now: NOW, average: "always" });
      const review = await getWeeklyReview(DB, U, "2026-12-16", NOW);
      const overview = await getOverview(DB, U, NOW);
      const expected = plan.budgets.budgets.filter((b) => budgetLevel(b) === "near" || budgetLevel(b) === "over").map((b) => b.categoryId);
      expect(expected).toEqual([FOOD]);
      expect(review?.budgetsNearLimit.map((b) => b.categoryId)).toEqual(expected);
      const { limit, spent } = monthTotals(plan.budgets.budgets);
      expect(overview.budgets).toEqual({ count: plan.budgets.budgets.length, limit, spent });
    } finally {
      await setAlert(FOOD, 80);
      await setAlert(GROCERIES, 80);
    }
  });

  it("reads no settings row in the plan batch when the caller already has them", async () => {
    const { getDaySettings } = await import("../settings/settings.service");
    const settings = await getDaySettings(DB, U);
    const m = meter(DB);
    const own = await loadPlan(m.DB, U, { month: "2026-12", now: NOW, average: "always" });
    const readOwn = m.rowsRead;
    m.reset();
    const given = await loadPlan(m.DB, U, { month: "2026-12", now: NOW, average: "always", settings });
    expect(m.rowsRead).toBe(readOwn - 1);
    expect(given.plan).toEqual(own.plan);
  });
});

describe("savings counted once", () => {
  it("does not count an Investments spend paid from a counts-as-savings account again", async () => {
    const before = (await loadPlan(DB, U, { month: "2026-12", now: NOW, average: "always" })).plan;
    const row = transaction(U, "expense", 400_000, RD, "2026-12-06", INVEST);
    await row.run();
    const { plan } = await loadPlan(DB, U, { month: "2026-12", now: NOW, average: "always" });
    expect(plan.savings).toEqual(before.savings);
    expect(plan.spent).toEqual(before.spent);
    expect(plan.leftToSpend).toBe(before.leftToSpend);
    await DB.prepare("update transactions set deleted_at = 1 where amount = 400000 and account_id = ?").bind(RD).run();
  });
});

describe("writes that feed the plan", () => {
  it("saves take-home pay and the split, and turns the split off with null", async () => {
    expect(updateSettingsSchema.safeParse({ split: { needs: 50, wants: 30, savings: 10 } }).success).toBe(false);
    expect(updateSettingsSchema.safeParse({ monthlyIncome: 0 }).success).toBe(false);
    const input = updateSettingsSchema.parse({ monthlyIncome: 9_000_000, split: { needs: 60, wants: 20, savings: 20 } });
    const saved = await updateSettings(DB, U, input);
    expect(saved.ok && saved.value).toMatchObject({ monthlyIncome: 9_000_000, split: { needs: 60, wants: 20, savings: 20 } });
    await updateSettings(DB, U, updateSettingsSchema.parse({ split: null }));
    expect(await getSettings(DB, U)).toMatchObject({ monthlyIncome: 9_000_000, split: null });
    await updateSettings(DB, U, updateSettingsSchema.parse({ monthlyIncome: 8_800_000, split: { needs: 50, wants: 30, savings: 20 } }));
  });

  it("refuses a bucket on an income category", async () => {
    expect(await updateCategory(DB, U, SALARY, { bucket: "need" })).toEqual({ ok: false, error: "INCOME_BUCKET" });
    const done = await updateCategory(DB, U, OTHER, { bucket: "want" });
    expect(done.ok && done.value.bucket).toBe("want");
  });

  it("saves many buckets and adds missing defaults in one batch, ignoring ids that aren't the person's spending categories", async () => {
    const m = meter(DB);
    const input = setBucketsSchema.parse({
      items: [
        { id: OTHER, bucket: null },
        { id: SNACKS, bucket: "need" },
        { id: SALARY, bucket: "want" },
        { id: LA_FOOD, bucket: "need" },
      ],
      addDefaults: ["investments", "emi"],
    });
    const list = await setBuckets(m.DB, U, input);
    expect(m.queries).toBe(1);
    const byName = Object.fromEntries(list.map((c) => [c.name, c.bucket]));
    expect(byName).toMatchObject({ Other: null, Snacks: "need", Salary: null, Investments: "savings", EMI: "need" });
    expect(list.filter((c) => c.name === "Investments")).toHaveLength(1);
    const theirs = await DB.prepare("select bucket from categories where id = ?").bind(LA_FOOD).first<{ bucket: string }>();
    expect(theirs?.bucket).toBe("want");
  });

  it("switches an account's counts-as-savings, and new investment accounts start on", async () => {
    const changed = await updateAccount(DB, U, WALLET, { countsAsSavings: true });
    expect(changed.ok && changed.value.countsAsSavings).toBe(true);
    const made = await createAccount(DB, U, createAccountSchema.parse({ id: uuid(50), name: "Zerodha", type: "investment" }));
    expect(made.ok && made.value.countsAsSavings).toBe(true);
    const bank = await createAccount(DB, U, createAccountSchema.parse({ id: uuid(51), name: "Salary", type: "savings" }));
    expect(bank.ok && bank.value.countsAsSavings).toBe(false);
    expect((await findAccount(DB, U, WALLET))?.countsAsSavings).toBe(true);
  });

  it("refuses counts-as-savings on a credit card", async () => {
    expect(await updateAccount(DB, U, CARD, { countsAsSavings: true })).toEqual({ ok: false, error: "SAVINGS_TYPE" });
    expect((await updateAccount(DB, U, CARD, { countsAsSavings: false })).ok).toBe(true);
    const card = createAccountSchema.parse({ id: uuid(52), name: "Card", type: "credit_card", countsAsSavings: true });
    expect(await createAccount(DB, U, card)).toEqual({ ok: false, error: "SAVINGS_TYPE" });
    expect(accountsFailure("SAVINGS_TYPE").body.issues).toEqual([{ path: "countsAsSavings", message: SAVINGS_TYPE_MESSAGE }]);
  });
});
