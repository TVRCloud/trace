import { readFileSync } from "node:fs";
import { join } from "node:path";
import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { applyMigrations, meter, startD1 } from "../../test/d1-harness";

// The monthly totals rollup (ADR 0036 v2) against a real local D1: the six triggers keep category_month_totals and
// transfer_month_totals equal to a full recount through every kind of write, 500 seeded random operations, compared
// after every step. Also pins the nine triggers (a rebuilt `transactions` table would drop them) and measures the rows
// each write adds (D1 Free bills rows written).

const SEED = 20261213;
const OPERATIONS = 500;
const USERS = ["u1", "u2"];
const uuid = (n: number) => `0195f3a0-0000-7000-8000-${String(n).padStart(12, "0")}`;
const accountsOf = (u: number) => [1, 2, 3, 4].map((i) => uuid(u * 100 + i));
const expenseCategories = (u: number) => [11, 12, 13, 14].map((i) => uuid(u * 100 + i));
const incomeCategories = (u: number) => [21, 22].map((i) => uuid(u * 100 + i));
const MONTHS = ["2026-09", "2026-10", "2026-11", "2026-12"];

/** mulberry32: a small seeded PRNG, so a failure replays. */
function prng(seed: number) {
  let a = seed;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

async function seed(DB: D1Database) {
  const now = Date.now();
  const stmts = [];
  for (const [u, user] of USERS.entries()) {
    stmts.push(DB.prepare("insert into user (id, name, email) values (?, ?, ?)").bind(user, user, `${user}@example.com`));
    stmts.push(DB.prepare("insert into user_settings (user_id, updated_at) values (?, ?)").bind(user, now));
    for (const [i, id] of accountsOf(u + 1).entries()) {
      const type = ["bank", "credit_card", "savings", "cash"][i]!;
      stmts.push(DB.prepare("insert into accounts (id, user_id, name, type, counts_as_savings, created_at, updated_at) values (?, ?, ?, ?, ?, ?, ?)").bind(id, user, `A${i}`, type, type === "savings" ? 1 : 0, now, now));
    }
    for (const id of expenseCategories(u + 1)) stmts.push(DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', ?, ?, ?)").bind(id, user, id, now, now));
    for (const id of incomeCategories(u + 1)) stmts.push(DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'income', ?, ?, ?)").bind(id, user, id, now, now));
  }
  await DB.batch(stmts);
}

const CATEGORY_RECOUNT = `select user_id, substr(local_date, 1, 7) as month, category_id, account_id, type, sum(amount) as amount, count(*) as n
  from transactions where deleted_at is null and type <> 'transfer' group by 1, 2, 3, 4, 5`;
const CATEGORY_CACHE = "select user_id, month, category_id, account_id, type, amount, n from category_month_totals where n <> 0 or amount <> 0";
const TRANSFER_RECOUNT = `select user_id, substr(local_date, 1, 7) as month, account_id, to_account_id, sum(amount) as amount, count(*) as n
  from transactions where deleted_at is null and type = 'transfer' group by 1, 2, 3, 4`;
const TRANSFER_CACHE = "select user_id, month, account_id, to_account_id, amount, n from transfer_month_totals where n <> 0 or amount <> 0";

/** Rows in A but not B plus rows in B but not A, for both tables; and rows with a negative count. All 0 when the rollup is right. */
async function drift(DB: D1Database): Promise<number> {
  const count = async (a: string, b: string) => (await DB.prepare(`select count(*) as n from (${a} except ${b})`).first<{ n: number }>())!.n;
  const negative = (await DB.prepare("select (select count(*) from category_month_totals where n < 0) + (select count(*) from transfer_month_totals where n < 0) as n").first<{ n: number }>())!.n;
  return (
    (await count(CATEGORY_RECOUNT, CATEGORY_CACHE)) + (await count(CATEGORY_CACHE, CATEGORY_RECOUNT)) + (await count(TRANSFER_RECOUNT, TRANSFER_CACHE)) + (await count(TRANSFER_CACHE, TRANSFER_RECOUNT)) + negative
  );
}

describe("month totals rollup", () => {
  let DB: D1Database;
  let dispose: () => Promise<void>;
  beforeAll(async () => {
    ({ DB, dispose } = await startD1());
    await seed(DB);
  }, 60_000);
  afterAll(async () => {
    await dispose?.();
  });

  it("has the six rollup triggers and the three balance triggers after every migration", async () => {
    const names = (await DB.prepare("select name from sqlite_master where type = 'trigger' and tbl_name = 'transactions' order by name").all<{ name: string }>()).results.map((r) => r.name);
    expect(names).toEqual([
      "transactions_balance_delete",
      "transactions_balance_insert",
      "transactions_balance_update",
      "transactions_cmt_delete",
      "transactions_cmt_insert",
      "transactions_cmt_update",
      "transactions_tmt_delete",
      "transactions_tmt_insert",
      "transactions_tmt_update",
    ]);
  });

  it(`equals a full recount after every one of ${OPERATIONS} seeded random operations`, async () => {
    const rand = prng(SEED);
    const pick = <T>(list: readonly T[]): T => list[Math.floor(rand() * list.length)]!;
    const date = () => `${pick(MONTHS)}-${pick(["01", "09", "15", "28", "30"])}`;
    const ids: { id: string; user: number }[] = [];
    let next = 1;
    let userGone = false;
    const log: string[] = [];

    const create = async (u: number, type: "expense" | "income" | "transfer") => {
      const accounts = accountsOf(u + 1);
      const from = pick(accounts);
      const to = type === "transfer" ? pick(accounts.filter((a) => a !== from)) : null;
      const category = type === "transfer" ? null : pick(type === "expense" ? expenseCategories(u + 1) : incomeCategories(u + 1));
      const id = uuid(10_000 + next++);
      await DB.prepare(
        "insert into transactions (id, user_id, type, amount, account_id, to_account_id, category_id, occurred_at, local_date, payee, created_at, updated_at) values (?, ?, ?, ?, ?, ?, ?, 1, ?, 'P', 1, 1)",
      )
        .bind(id, USERS[u], type, 1 + Math.floor(rand() * 5000), from, to, category, date())
        .run();
      ids.push({ id, user: u });
      return `create ${type}`;
    };

    for (let step = 1; step <= OPERATIONS; step++) {
      // A user delete in the middle: no rollup rows may be left for them, the other user goes on.
      if (step === 350 && !userGone) {
        await DB.prepare("delete from user where id = 'u2'").run();
        userGone = true;
        for (let i = ids.length - 1; i >= 0; i--) if (ids[i]!.user === 1) ids.splice(i, 1);
        expect((await DB.prepare("select count(*) as n from category_month_totals where user_id = 'u2'").first<{ n: number }>())!.n).toBe(0);
        expect((await DB.prepare("select count(*) as n from transfer_month_totals where user_id = 'u2'").first<{ n: number }>())!.n).toBe(0);
      }
      const live = userGone ? [0] : [0, 1];
      const target = ids.length ? pick(ids) : null;
      const roll = rand();
      let what: string;
      if (!target || roll < 0.2) what = await create(pick(live), pick(["expense", "expense", "income", "transfer"] as const));
      else {
        const u = target.user;
        const row = (await DB.prepare("select type, account_id, to_account_id, deleted_at from transactions where id = ?").bind(target.id).first<{ type: string; account_id: string; to_account_id: string | null; deleted_at: number | null }>())!;
        const accounts = accountsOf(u + 1);
        const bind = (sql: string, ...values: unknown[]) => DB.prepare(sql).bind(...values, target.id).run();
        const op = Math.floor(rand() * 13);
        if (op === 0) {
          what = "edit amount";
          await bind("update transactions set amount = ?, updated_at = 2 where id = ?", 1 + Math.floor(rand() * 5000));
        } else if (op === 1) {
          what = "edit date (maybe across a month)";
          await bind("update transactions set local_date = ?, updated_at = 2 where id = ?", date());
        } else if (op === 2) {
          what = "edit category";
          if (row.type === "transfer") what = await create(u, "expense");
          else await bind("update transactions set category_id = ? where id = ?", pick(row.type === "expense" ? expenseCategories(u + 1) : incomeCategories(u + 1)));
        } else if (op === 3) {
          what = "edit paying account";
          await bind("update transactions set account_id = ? where id = ?", pick(accounts.filter((a) => a !== row.to_account_id && a !== row.account_id)));
        } else if (op === 4) {
          what = "edit to account";
          if (row.type === "transfer") await bind("update transactions set to_account_id = ? where id = ?", pick(accounts.filter((a) => a !== row.account_id && a !== row.to_account_id)));
          else what = await create(u, "transfer");
        } else if (op === 5) {
          what = "edit type expense <-> income";
          if (row.type === "transfer") what = await create(u, "income");
          else {
            const type = row.type === "expense" ? "income" : "expense";
            await bind("update transactions set type = ?, category_id = ? where id = ?", type, pick(type === "expense" ? expenseCategories(u + 1) : incomeCategories(u + 1)));
          }
        } else if (op === 6) {
          what = "edit type to transfer";
          if (row.type === "transfer") await bind("update transactions set type = 'expense', category_id = ?, to_account_id = null where id = ?", pick(expenseCategories(u + 1)));
          else await bind("update transactions set type = 'transfer', category_id = null, to_account_id = ? where id = ?", pick(accounts.filter((a) => a !== row.account_id)));
        } else if (op === 7) {
          what = "edit payee only";
          await bind("update transactions set payee = ?, note = 'n' where id = ?", `Payee ${step}`);
        } else if (op === 8) {
          what = "soft delete";
          await bind("update transactions set deleted_at = 5 where id = ?");
        } else if (op === 9) {
          what = "delete again (same value)";
          await bind("update transactions set deleted_at = deleted_at, updated_at = 7 where id = ?");
        } else if (op === 10) {
          what = "restore";
          await bind("update transactions set deleted_at = null where id = ?");
        } else if (op === 11) {
          what = "hard delete";
          await bind("delete from transactions where id = ?");
          ids.splice(ids.indexOf(target), 1);
        } else {
          what = "set every column to its own value";
          await bind("update transactions set amount = amount, type = type, account_id = account_id, category_id = category_id, local_date = local_date where id = ?");
        }
      }
      log.push(what);
      const d = await drift(DB);
      if (d !== 0) throw new Error(`rollup drifted by ${d} rows at step ${step} (${what}), seed ${SEED}; last steps: ${log.slice(-5).join(", ")}`);
    }
    // The rollup is not empty: the run exercised it.
    expect((await DB.prepare("select count(*) as n from category_month_totals where n <> 0").first<{ n: number }>())!.n).toBeGreaterThan(5);
    expect((await DB.prepare("select count(*) as n from transfer_month_totals where n <> 0").first<{ n: number }>())!.n).toBeGreaterThan(2);
  }, 240_000);

  it("a backfill rebuilds the same rows as the triggers kept", async () => {
    await DB.prepare("delete from category_month_totals").run();
    await DB.prepare("delete from transfer_month_totals").run();
    expect(await drift(DB)).toBeGreaterThan(0);
    await DB.prepare(
      `insert or replace into category_month_totals (user_id, month, category_id, account_id, type, amount, n)
       select user_id, substr(local_date, 1, 7), category_id, account_id, type, sum(amount), count(*) from transactions where deleted_at is null and type <> 'transfer' group by 1, 2, 3, 4, 5`,
    ).run();
    await DB.prepare(
      `insert or replace into transfer_month_totals (user_id, month, account_id, to_account_id, amount, n)
       select user_id, substr(local_date, 1, 7), account_id, to_account_id, sum(amount), count(*) from transactions where deleted_at is null and type = 'transfer' group by 1, 2, 3, 4`,
    ).run();
    expect(await drift(DB)).toBe(0);
  });
});

describe("scripts/rollup-check.sql", () => {
  it("reads 0 everywhere but 9 triggers on a good database, and sees a drifted cache", async () => {
    const { DB, dispose } = await startD1();
    try {
      await seed(DB);
      const [a, b] = accountsOf(1);
      const cat = expenseCategories(1)[0]!;
      await DB.prepare("insert into transactions (id, user_id, type, amount, account_id, to_account_id, category_id, occurred_at, local_date, created_at, updated_at) values (?, 'u1', 'expense', 100, ?, null, ?, 1, '2026-12-01', 1, 1)").bind(uuid(1), a, cat).run();
      await DB.prepare("insert into transactions (id, user_id, type, amount, account_id, to_account_id, category_id, occurred_at, local_date, created_at, updated_at) values (?, 'u1', 'transfer', 50, ?, ?, null, 1, '2026-12-02', 1, 1)").bind(uuid(2), a, b).run();
      const script = readFileSync(join(import.meta.dirname, "../../../scripts/rollup-check.sql"), "utf8");
      expect(script).not.toMatch(/^\s*(insert|update|delete|drop|alter|create)\b/im);
      const good = await DB.prepare(script).first();
      expect(good).toEqual({ category_missing: 0, category_extra: 0, transfer_missing: 0, transfer_extra: 0, balance_missing: 0, balance_extra: 0, negative_counts: 0, triggers: 9 });
      await DB.prepare("update category_month_totals set amount = amount + 1").run();
      await DB.prepare("update account_balances set delta = delta + 1 where account_id = ?").bind(a).run();
      await DB.prepare("delete from transfer_month_totals").run();
      expect(await DB.prepare(script).first()).toMatchObject({ category_missing: 1, category_extra: 1, balance_missing: 1, balance_extra: 1, transfer_missing: 1, transfer_extra: 0 });
    } finally {
      await dispose();
    }
  }, 60_000);
});

describe("rows written by the rollup", () => {
  /** The rows each write bills with and without migration 0018 (the same writes on two databases). */
  it("adds a few rows per write, none for a payee edit (numbers go in ADR 0036)", async () => {
    const withRollup = await startD1();
    const without = await startD1({ migrate: false });
    await applyMigrations(without.DB, (f) => !f.startsWith("0018"));
    try {
      const measure = async (DB: D1Database) => {
        await seed(DB);
        const m = meter(DB);
        const [a, b] = accountsOf(1);
        const cat = expenseCategories(1)[0]!;
        const out: Record<string, number> = {};
        const run = async (name: string, sql: string, ...values: unknown[]) => {
          m.reset();
          await m.DB.prepare(sql).bind(...values).run();
          out[name] = m.rowsWritten;
        };
        const insert = "insert into transactions (id, user_id, type, amount, account_id, to_account_id, category_id, occurred_at, local_date, created_at, updated_at) values (?, 'u1', ?, ?, ?, ?, ?, 1, ?, 1, 1)";
        // A first write to a month adds the rollup row; a second to the same group only updates it.
        await run("create expense (first in its month)", insert, uuid(1), "expense", 100, a, null, cat, "2026-12-01");
        await run("create expense (month already there)", insert, uuid(2), "expense", 200, a, null, cat, "2026-12-02");
        await run("create income", insert, uuid(3), "income", 900, a, null, incomeCategories(1)[0], "2026-12-03");
        await run("create transfer", insert, uuid(4), "transfer", 300, a, b, null, "2026-12-04");
        await run("edit amount", "update transactions set amount = 250, updated_at = 2 where id = ?", uuid(2));
        await run("edit category", "update transactions set category_id = ?, updated_at = 2 where id = ?", expenseCategories(1)[1], uuid(2));
        await run("edit date to another month", "update transactions set local_date = '2026-11-05', updated_at = 2 where id = ?", uuid(2));
        await run("edit payee only", "update transactions set payee = 'Swiggy', updated_at = 2 where id = ?", uuid(2));
        await run("soft delete", "update transactions set deleted_at = 5, updated_at = 2 where id = ?", uuid(2));
        await run("restore", "update transactions set deleted_at = null, updated_at = 2 where id = ?", uuid(2));
        await run("hard delete", "delete from transactions where id = ?", uuid(3));
        return out;
      };
      const after = await measure(withRollup.DB);
      const before = await measure(without.DB);
      const rows = Object.keys(after).map((k) => ({ write: k, before: before[k]!, after: after[k]!, added: after[k]! - before[k]! }));
      console.info(`rows written per write, without and with the rollup:\n${rows.map((r) => `  ${r.write}: ${r.before} -> ${r.after} (+${r.added})`).join("\n")}`);
      expect(rows.find((r) => r.write === "edit payee only")!.added).toBe(0);
      for (const r of rows) expect(r.added).toBeLessThanOrEqual(3);
      expect(rows.find((r) => r.write === "create expense (month already there)")!.added).toBe(1);
    } finally {
      await withRollup.dispose();
      await without.dispose();
    }
  }, 120_000);
});
