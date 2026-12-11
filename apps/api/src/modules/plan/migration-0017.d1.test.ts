/// <reference types="node" />
import { mkdtempSync, readFileSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { D1Database } from "@cloudflare/workers-types";
import { getPlatformProxy } from "wrangler";
import { afterAll, beforeAll, describe, expect, it } from "vitest";

// Migration 0017 (ADR 0036) on data shaped like production before it: default buckets by name, "counts as savings"
// from account type and recent income, and the balance triggers (ADR 0033) still in place and working after it.

const DRIZZLE = join(import.meta.dirname, "../../../drizzle");
const migrations = readdirSync(DRIZZLE).filter((f) => f.endsWith(".sql")).sort();

let dir: string;
let dispose: () => Promise<void>;
let DB: D1Database;

async function apply(files: string[]) {
  for (const file of files) {
    for (const sql of readFileSync(join(DRIZZLE, file), "utf8").split("--> statement-breakpoint")) if (sql.trim()) await DB.prepare(sql).run();
  }
}

const U = "u1";
const daysAgo = (n: number) => new Date(Date.now() - n * 86_400_000).toISOString().slice(0, 10);
let tx = 0;
const transaction = (type: string, amount: number, account: string, date: string, category: string | null, to: string | null = null) =>
  DB.prepare(
    "insert into transactions (id, user_id, type, amount, account_id, to_account_id, category_id, occurred_at, local_date, created_at, updated_at) values (?, ?, ?, ?, ?, ?, ?, 1, ?, 1, 1)",
  ).bind(`00000000-0000-7000-8000-${String((tx += 1)).padStart(12, "0")}`, U, type, amount, account, to, category, date);

beforeAll(async () => {
  dir = mkdtempSync(join(tmpdir(), "trace-d1-"));
  const proxy = await getPlatformProxy<{ DB: D1Database }>({ configPath: join(DRIZZLE, "../wrangler.jsonc"), persist: { path: dir } });
  DB = proxy.env.DB;
  dispose = proxy.dispose;
  await apply(migrations.filter((f) => f < "0017"));
  const category = (id: string, kind: string, name: string, parent: string | null = null) =>
    DB.prepare("insert into categories (id, user_id, kind, name, parent_id, created_at, updated_at) values (?, ?, ?, ?, ?, 5, 5)").bind(id, U, kind, name, parent);
  const account = (id: string, type: string) =>
    DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, ?, ?, 5, 5)").bind(id, U, id, type);
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, 'u1', 'u1@example.com')").bind(U),
    DB.prepare("insert into user_settings (user_id, updated_at) values (?, 5)").bind(U),
    category("food", "expense", "Food"),
    category("rent", "expense", "Rent"),
    category("groceries", "expense", " groceries "),
    category("subs", "expense", "Subscriptions"),
    category("other", "expense", "Other"),
    category("pets", "expense", "Pets"),
    category("salary", "income", "Salary"),
    category("food-sub", "expense", "Food", "food"),
    account("bank", "bank"),
    account("salary-savings", "savings"),
    account("old-savings", "savings"),
    account("rd", "savings"),
    account("zerodha", "investment"),
    account("card", "credit_card"),
  ]);
  await DB.batch([
    transaction("income", 8_800_000, "salary-savings", daysAgo(10), "salary"),
    transaction("income", 100_000, "old-savings", daysAgo(120), "salary"),
    transaction("expense", 50_000, "bank", daysAgo(3), "food"),
    transaction("transfer", 300_000, "salary-savings", daysAgo(2), null, "rd"),
  ]);
  await apply(migrations.filter((f) => f >= "0017"));
}, 60_000);

afterAll(async () => {
  await dispose?.();
  rmSync(dir, { recursive: true, force: true });
});

describe("migration 0017", () => {
  it("sorts the default top-level spending categories by name, and leaves Other, custom, sub and income ones not sorted", async () => {
    const rows = (await DB.prepare("select id, bucket, updated_at from categories order by id").all<{ id: string; bucket: string | null; updated_at: number }>()).results;
    expect(Object.fromEntries(rows.map((r) => [r.id, r.bucket]))).toEqual({
      food: "want",
      "food-sub": null,
      groceries: "need",
      other: null,
      pets: null,
      rent: "need",
      salary: null,
      subs: "want",
    });
    // No open form reads the backfill as a change from another device.
    expect(rows.every((r) => r.updated_at === 5)).toBe(true);
  });

  it("counts investment accounts and savings accounts with no income in 90 days as savings", async () => {
    const rows = (await DB.prepare("select id, counts_as_savings as on_ from accounts order by id").all<{ id: string; on_: number }>()).results;
    expect(Object.fromEntries(rows.map((r) => [r.id, r.on_]))).toEqual({
      bank: 0,
      card: 0,
      "old-savings": 1,
      rd: 1,
      "salary-savings": 0,
      zerodha: 1,
    });
  });

  it("adds the plan settings as empty (no take-home pay, split off)", async () => {
    const row = await DB.prepare("select monthly_income, split_needs, split_wants, split_savings from user_settings where user_id = ?").bind(U).first();
    expect(row).toEqual({ monthly_income: null, split_needs: null, split_wants: null, split_savings: null });
  });

  it("keeps the balance triggers, which still match a full recount after new writes", async () => {
    const triggers = (await DB.prepare("select name from sqlite_master where type = 'trigger' and tbl_name = 'transactions'").all<{ name: string }>()).results;
    expect(triggers.length).toBeGreaterThanOrEqual(3);
    await DB.batch([transaction("expense", 1_000, "bank", daysAgo(0), "rent"), transaction("transfer", 2_000, "bank", daysAgo(0), null, "zerodha")]);
    await DB.prepare("update transactions set amount = amount + 7 where local_date = ?").bind(daysAgo(3)).run();
    const recount = (
      await DB.prepare(
        `select id, sum(delta) as delta, sum(n) as n from (
           select account_id as id, case type when 'income' then amount else -amount end as delta, 1 as n from transactions where deleted_at is null
           union all select to_account_id, amount, 1 from transactions where deleted_at is null and type = 'transfer')
         group by id order by id`,
      ).all<{ id: string; delta: number; n: number }>()
    ).results;
    const rollup = (await DB.prepare("select account_id as id, delta, n from account_balances where n <> 0 order by account_id").all<{ id: string; delta: number; n: number }>()).results;
    expect(rollup).toEqual(recount);
  });
});
