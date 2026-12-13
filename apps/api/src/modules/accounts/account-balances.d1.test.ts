import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { meter, startD1 } from "../../test/d1-harness";
import { getDaySettings, getSettings } from "../settings/settings.service";
import { createTransaction, deleteTransaction, updateTransaction } from "../transactions/transactions.service";
import { deleteAccount } from "./accounts.service";
import { findAccount, listAccounts } from "./accounts.reads";

// The account_balances rollup (ADR 0033) against a real local D1: the triggers
// keep it equal to a full recount through every kind of write, and reading
// balances no longer scans the transactions. Also measures settings reads.

let DB: D1Database;
let dispose: () => Promise<void>;
const U = "u1";
const BANK = "0195f3a0-0000-7000-8000-00000000000a";
const CASH = "0195f3a0-0000-7000-8000-00000000000b";
const CARD = "0195f3a0-0000-7000-8000-00000000000c";
const FOOD = "0195f3a0-0000-7000-8000-0000000000f0";
const PAY = "0195f3a0-0000-7000-8000-0000000000f1";
const HISTORY = 3000;

/** What the balances are from scratch (the query listAccounts ran before the rollup). */
const OLD_BALANCES = `
  select account_id as id, sum(case type when 'income' then amount else -amount end) as delta, count(*) as n
    from transactions where user_id = ? and deleted_at is null group by account_id
  union all
  select to_account_id as id, sum(amount) as delta, count(*) as n
    from transactions where user_id = ? and deleted_at is null and type = 'transfer' group by to_account_id`;

async function recount(): Promise<Record<string, { delta: number; n: number }>> {
  const rows = (await DB.prepare(OLD_BALANCES).bind(U, U).all<{ id: string; delta: number; n: number }>()).results;
  const out: Record<string, { delta: number; n: number }> = {};
  for (const r of rows) {
    const o = (out[r.id] ??= { delta: 0, n: 0 });
    o.delta += r.delta;
    o.n += r.n;
  }
  return out;
}

async function rollup(): Promise<Record<string, { delta: number; n: number }>> {
  const rows = (await DB.prepare("select account_id as id, delta, n from account_balances where user_id = ? and n <> 0").bind(U).all<{ id: string; delta: number; n: number }>()).results;
  return Object.fromEntries(rows.map((r) => [r.id, { delta: r.delta, n: r.n }]));
}

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  const now = Date.now();
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, 'u1', 'u1@example.com')").bind(U),
    DB.prepare("insert into user_settings (user_id, updated_at) values (?, ?)").bind(U, now),
    DB.prepare("insert into accounts (id, user_id, name, type, opening_balance, created_at, updated_at) values (?, ?, 'Bank', 'bank', 100000, ?, ?)").bind(BANK, U, now, now),
    DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Cash', 'cash', ?, ?)").bind(CASH, U, now, now),
    DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Card', 'cash', ?, ?)").bind(CARD, U, now, now),
    DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', 'Food', ?, ?)").bind(FOOD, U, now, now),
    DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'income', 'Pay', ?, ?)").bind(PAY, U, now, now),
  ]);
  // A few years of history: expenses, some income, some transfers to cash (every insert goes through the trigger).
  await DB.prepare(
    `with recursive s(i) as (select 1 union all select i + 1 from s where i < ?)
     insert into transactions (id, user_id, type, amount, account_id, to_account_id, category_id, occurred_at, local_date, created_at, updated_at)
     select printf('00000000-0000-7000-8000-%012d', i), ?,
            case when i % 10 = 0 then 'income' when i % 7 = 0 then 'transfer' else 'expense' end,
            100 + i,
            case when i % 3 = 0 then ? else ? end,
            case when i % 10 <> 0 and i % 7 = 0 then (case when i % 3 = 0 then ? else ? end) else null end,
            case when i % 10 = 0 then ? when i % 7 = 0 then null else ? end,
            i, date('2023-01-01', '+' || (i % 1000) || ' days'), i, i
       from s`,
  )
    .bind(HISTORY, U, CARD, BANK, CASH, CARD, PAY, FOOD)
    .run();
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("account_balances rollup", () => {
  it("has its three triggers after every migration (a rebuilt transactions table would drop them)", async () => {
    const names = (await DB.prepare("select name from sqlite_master where type = 'trigger' and tbl_name = 'transactions' and name like 'transactions_balance_%' order by name").all<{ name: string }>()).results.map((r) => r.name);
    expect(names).toEqual(["transactions_balance_delete", "transactions_balance_insert", "transactions_balance_update"]);
  });

  it("matches a full recount after bulk inserts", async () => {
    expect(await rollup()).toEqual(await recount());
  });

  it("stays equal through create, edit (amount, type, account), soft delete, restore and a repeated delete", async () => {
    const id = "0195f3a0-0000-7000-8000-0000000000aa";
    const t = await createTransaction(DB, U, { id, type: "expense", amount: 5000, accountId: BANK, toAccountId: null, categoryId: FOOD, occurredAt: 1, localDate: "2026-12-01", payee: null, note: null });
    expect(t.ok).toBe(true);
    expect(await rollup()).toEqual(await recount());
    await updateTransaction(DB, U, id, { amount: 7000 });
    expect(await rollup()).toEqual(await recount());
    await updateTransaction(DB, U, id, { type: "transfer", toAccountId: CASH });
    expect(await rollup()).toEqual(await recount());
    await updateTransaction(DB, U, id, { accountId: CARD });
    expect(await rollup()).toEqual(await recount());
    await deleteTransaction(DB, U, id);
    await deleteTransaction(DB, U, id);
    expect(await rollup()).toEqual(await recount());
    await deleteTransaction(DB, U, id, true);
    expect(await rollup()).toEqual(await recount());
  });

  it("gives the same balances as before: opening balance plus the recount", async () => {
    const all = await listAccounts(DB, U);
    const expected = await recount();
    const bank = all.find((a) => a.id === BANK)!;
    expect(bank.balance).toBe(100000 + expected[BANK]!.delta);
    expect(bank.hasTransactions).toBe(true);
    expect(await findAccount(DB, U, BANK)).toEqual(bank);
    expect(await findAccount(DB, "someone-else", BANK)).toBeNull();
  });

  it("reads one rollup row per account instead of every transaction (rows read, before and after)", async () => {
    const m = meter(DB);
    // Before: the balance query listAccounts and findAccount both ran (findAccount read the whole list).
    await m.DB.prepare(OLD_BALANCES).bind(U, U).all();
    const before = m.rowsRead;
    m.reset();
    await listAccounts(m.DB, U);
    const list = m.rowsRead;
    m.reset();
    await findAccount(m.DB, U, BANK);
    const one = m.rowsRead;
    console.info(`rows read for balances with ${HISTORY} transactions: before ${before}, listAccounts now ${list}, findAccount now ${one}`);
    expect(before).toBeGreaterThan(HISTORY);
    expect(list).toBeLessThan(50);
    expect(one).toBeLessThan(20);
  });

  it("settings: currencyLocked by `exists`, not a count of every transaction (rows read, before and after)", async () => {
    const m = meter(DB);
    await m.DB.prepare(
      `select (select count(*) from accounts where user_id = ?1 and deleted_at is null and opening_balance <> 0)
            + (select count(*) from transactions where user_id = ?1 and deleted_at is null) as n`,
    )
      .bind(U)
      .all();
    const before = m.rowsRead;
    m.reset();
    const s = await getSettings(m.DB, U);
    const after = m.rowsRead;
    const afterStatements = m.statements;
    m.reset();
    await getDaySettings(m.DB, U);
    console.info(`rows read for GET /api/settings: before ${before}, now ${after}; overview's settings read: ${m.rowsRead}`);
    expect(s.currencyLocked).toBe(true);
    expect(before).toBeGreaterThan(HISTORY);
    expect(after).toBeLessThan(10);
    // One statement, no write (the row exists).
    expect(afterStatements).toBe(1);
    expect(m.rowsRead).toBeLessThanOrEqual(1);
  });

  it("removes the rollup with the account's user (delete cascade), and a deleted account deletes again as a success", async () => {
    const now = Date.now();
    const spare = "0195f3a0-0000-7000-8000-0000000000dd";
    await DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Spare', 'cash', ?, ?)").bind(spare, U, now, now).run();
    expect(await deleteAccount(DB, U, spare)).toEqual({ ok: true, value: null });
    expect(await deleteAccount(DB, U, spare)).toEqual({ ok: true, value: null });
    expect((await deleteAccount(DB, "someone-else", spare)).ok).toBe(false);
    await DB.prepare("delete from user where id = ?").bind(U).run();
    const left = await DB.prepare("select count(*) as n from account_balances").first<{ n: number }>();
    expect(left?.n).toBe(0);
  });
});
