import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { raceBeforeWrite, startD1 } from "../../test/d1-harness";
import { createTransaction, deleteTransaction } from "../transactions/transactions.service";
import { deleteAccount } from "./accounts.service";
import { findAccount } from "./accounts.reads";

// Deleting an account against a real local D1: the server refuses exactly when `hasTransactions` is true (live
// transactions only, incoming transfers too), so a client that hides Delete by it is never refused.

let DB: D1Database;
let dispose: () => Promise<void>;
const U = "u1";
const uuid = (n: number) => `0195f3a0-0000-7000-8000-${String(n).padStart(12, "0")}`;
const BANK = uuid(1);
const FOOD = uuid(2);

let next = 100;
async function account(type = "cash") {
  const id = uuid((next += 1));
  const now = Date.now();
  await DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'A', ?, ?, ?)").bind(id, U, type, now, now).run();
  return id;
}
const spend = (accountId: string) =>
  createTransaction(DB, U, { id: uuid((next += 1)), type: "expense", amount: 500, accountId, toAccountId: null, categoryId: FOOD, occurredAt: 1, localDate: "2026-12-01", payee: null, note: null });
const move = (from: string, to: string) =>
  createTransaction(DB, U, { id: uuid((next += 1)), type: "transfer", amount: 500, accountId: from, toAccountId: to, categoryId: null, occurredAt: 1, localDate: "2026-12-01", payee: null, note: null });
const txCount = async (id: string) =>
  (await DB.prepare("select count(*) n from transactions where account_id = ?1 or to_account_id = ?1").bind(id).first<{ n: number }>())!.n;

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  const now = Date.now();
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, 'u1', 'u1@example.com')").bind(U),
    DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Bank', 'bank', ?, ?)").bind(BANK, U, now, now),
    DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', 'Food', ?, ?)").bind(FOOD, U, now, now),
  ]);
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("deleteAccount follows hasTransactions", () => {
  it("refuses an account a live transaction uses", async () => {
    const id = await account();
    await spend(id);
    expect((await findAccount(DB, U, id))?.hasTransactions).toBe(true);
    expect(await deleteAccount(DB, U, id)).toEqual({ ok: false, error: "HAS_TRANSACTIONS" });
  });

  it("refuses an account only an incoming transfer uses", async () => {
    const id = await account();
    await move(BANK, id);
    expect((await findAccount(DB, U, id))?.hasTransactions).toBe(true);
    expect(await deleteAccount(DB, U, id)).toEqual({ ok: false, error: "HAS_TRANSACTIONS" });
  });

  it("deletes an account whose transactions are all deleted: its own trash goes, deleted transfers stay but can't come back", async () => {
    const id = await account();
    const out = await spend(id);
    const moved = await move(BANK, id);
    if (!out.ok || !moved.ok) throw new Error("setup");
    await deleteTransaction(DB, U, out.value.id);
    await deleteTransaction(DB, U, moved.value.id);
    expect((await findAccount(DB, U, id))?.hasTransactions).toBe(false);
    expect(await deleteAccount(DB, U, id)).toEqual({ ok: true, value: null });
    expect(await findAccount(DB, U, id)).toBeNull();
    // Its own expense is gone for good; the transfer from the bank (the bank's history) stays in the trash.
    expect((await DB.prepare("select id from transactions where account_id = ?1 or to_account_id = ?1").bind(id).all<{ id: string }>()).results.map((r) => r.id)).toEqual([moved.value.id]);
    expect(await deleteTransaction(DB, U, out.value.id, true)).toEqual({ ok: false, error: { kind: "NOT_FOUND" } });
    // Undo of the transfer would put money on a deleted account: refused, still deleted, bank balance unchanged.
    const bank = (await findAccount(DB, U, BANK))!.balance;
    expect(await deleteTransaction(DB, U, moved.value.id, true)).toEqual({ ok: false, error: { kind: "NOT_FOUND" } });
    expect((await DB.prepare("select deleted_at from transactions where id = ?").bind(moved.value.id).first<{ deleted_at: number | null }>())?.deleted_at).not.toBeNull();
    expect((await findAccount(DB, U, BANK))!.balance).toBe(bank);
    // Deleting it again is still a success (ADR 0032).
    expect(await deleteAccount(DB, U, id)).toEqual({ ok: true, value: null });
  });

  it("deleting the other side of a transfer also blocks its restore from this side", async () => {
    const other = await account();
    const moved = await move(other, BANK);
    if (!moved.ok) throw new Error("setup");
    await deleteTransaction(DB, U, moved.value.id);
    expect(await deleteAccount(DB, U, other)).toEqual({ ok: true, value: null });
    expect(await deleteTransaction(DB, U, moved.value.id, true)).toEqual({ ok: false, error: { kind: "NOT_FOUND" } });
  });

  it("a restore onto live accounts still works", async () => {
    const id = await account();
    const moved = await move(BANK, id);
    if (!moved.ok) throw new Error("setup");
    await deleteTransaction(DB, U, moved.value.id);
    expect(await deleteTransaction(DB, U, moved.value.id, true)).toMatchObject({ ok: true, value: { id: moved.value.id } });
  });

  it("a transaction added between the check and the write stops the delete: nothing changes", async () => {
    const id = await account();
    const trashed = await spend(id);
    if (!trashed.ok) throw new Error("setup");
    await deleteTransaction(DB, U, trashed.value.id);
    const raced = raceBeforeWrite(DB, () => spend(id));
    expect(await deleteAccount(raced, U, id)).toEqual({ ok: false, error: "HAS_TRANSACTIONS" });
    expect((await findAccount(DB, U, id))?.hasTransactions).toBe(true);
    // The trash was not emptied either: the batch rolled back as a whole.
    expect(await txCount(id)).toBe(2);
  });

  it("keeps a credit card's line clean on delete", async () => {
    const id = await account("credit_card");
    const now = Date.now();
    const line = uuid((next += 1));
    await DB.batch([
      DB.prepare("insert into credit_lines (id, user_id, created_at, updated_at) values (?, ?, ?, ?)").bind(line, U, now, now),
      DB.prepare("insert into account_cards (account_id, user_id, credit_line_id, updated_at) values (?, ?, ?, ?)").bind(id, U, line, now),
    ]);
    expect(await deleteAccount(DB, U, id)).toEqual({ ok: true, value: null });
    expect(await DB.prepare("select 1 from credit_lines where id = ?").bind(line).first()).toBeNull();
    expect(await DB.prepare("select 1 from account_cards where account_id = ?").bind(id).first()).toBeNull();
  });
});
