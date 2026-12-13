import type { D1Database } from "@cloudflare/workers-types";
import { Hono } from "hono";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { createAccount, updateAccount } from "../modules/accounts/accounts.service";
import { createBudget, deleteBudget, updateBudget } from "../modules/budgets/budgets.service";
import { createCategory, updateCategory } from "../modules/categories/categories.service";
import { createRecurring, deleteRecurring, updateRecurring } from "../modules/recurring/recurring.service";
import { discardCapture } from "../modules/review/review.service";
import { createTransaction, deleteTransaction, updateTransaction } from "../modules/transactions/transactions.service";
import { raceBeforeWrite, startD1 } from "../test/d1-harness";
import { WRITE_LIMITS, limitWrites } from "./rate-limit";

// Saves that survive a weak connection (ADR 0032, issue #56) against a real
// local D1: a create sent twice at once makes one row and never a 500, another
// person's id is refused, a repeated delete is a success, and an edit made
// from an old copy is a CONFLICT carrying the row as it is now.

let DB: D1Database;
let dispose: () => Promise<void>;
const U = "u1";
const OTHER = "u2";
const id = (n: number) => `0195f3a0-0000-7000-8000-${String(n).padStart(12, "0")}`;
const BANK = id(1);
const FOOD = id(2);

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, 'u1', 'u1@example.com'), (?, 'u2', 'u2@example.com')").bind(U, OTHER),
    DB.prepare("insert into user_settings (user_id, updated_at) values (?, 1), (?, 1)").bind(U, OTHER),
    DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Bank', 'bank', 1, 1)").bind(BANK, U),
    DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', 'Food', 1, 1)").bind(FOOD, U),
  ]);
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

const tx = (n: number) => ({
  id: id(n),
  type: "expense" as const,
  amount: 500,
  accountId: BANK,
  toAccountId: null,
  categoryId: FOOD,
  occurredAt: 1,
  localDate: "2026-12-10",
  payee: null,
  note: null,
});

describe("creates sent more than once", () => {
  it("transactions: five tries at once make one row, every answer ok", async () => {
    const results = await Promise.all(Array.from({ length: 5 }, () => createTransaction(DB, U, tx(100))));
    expect(results.every((r) => r.ok && r.value.id === id(100))).toBe(true);
    expect(results.filter((r) => r.ok && r.created).length).toBeGreaterThanOrEqual(1);
    const n = await DB.prepare("select count(*) as n from transactions where id = ?").bind(id(100)).first<{ n: number }>();
    expect(n?.n).toBe(1);
  });

  it("transactions: another person's id is ID_TAKEN, not a 500", async () => {
    expect(await createTransaction(DB, OTHER, tx(100))).toEqual({ ok: false, error: { kind: "ID_TAKEN" } });
  });

  it("accounts, categories, budgets and recurring: racing creates all succeed with one row", async () => {
    const accountInput = { id: id(200), name: "Wallet", type: "wallet" as const, openingBalance: 0, color: null, matchDigits: [] };
    const accounts = await Promise.all([1, 2, 3].map(() => createAccount(DB, U, accountInput as never)));
    expect(accounts.every((r) => r.ok && r.value.id === id(200))).toBe(true);

    const catInput = { id: id(300), kind: "expense" as const, name: "Travel", icon: "tag" as const, color: "graphite" as const };
    const cats = await Promise.all([1, 2, 3].map(() => createCategory(DB, U, catInput as never)));
    expect(cats.every((r) => r.ok && r.value.id === id(300))).toBe(true);

    const budgetInput = { id: id(400), categoryId: FOOD, month: "2026-12", amount: 10_000, alertPercent: 80, rollover: false, active: true };
    const budgets = await Promise.all([1, 2, 3].map(() => createBudget(DB, U, budgetInput as never)));
    expect(budgets.every((r) => r.ok && r.value.id === id(400))).toBe(true);

    const recInput = { ...tx(500), every: 1, unit: "month" as const, startDate: "2026-12-10", endDate: null, autoPost: false };
    const series = await Promise.all([1, 2, 3].map(() => createRecurring(DB, U, recInput as never)));
    expect(series.every((r) => r.ok && r.value.id === id(500))).toBe(true);

    expect((await createCategory(DB, OTHER, catInput as never)).ok).toBe(false);
    expect(await createBudget(DB, OTHER, budgetInput as never)).toEqual({ ok: false, error: "ID_TAKEN" });
  });
});

describe("repeated deletes", () => {
  it("succeed for the owner and stay not found for anyone else", async () => {
    const first = await deleteTransaction(DB, U, id(100));
    const again = await deleteTransaction(DB, U, id(100));
    expect(first.ok && again.ok).toBe(true);
    expect((await deleteTransaction(DB, OTHER, id(100))).ok).toBe(false);
    // Undo twice is fine too.
    expect((await deleteTransaction(DB, U, id(100), true)).ok).toBe(true);
    expect((await deleteTransaction(DB, U, id(100), true)).ok).toBe(true);

    expect(await deleteBudget(DB, U, id(400))).toEqual({ ok: true, value: null });
    expect(await deleteBudget(DB, U, id(400))).toEqual({ ok: true, value: null });
    expect((await deleteBudget(DB, OTHER, id(400))).ok).toBe(false);

    expect(await deleteRecurring(DB, U, id(500))).toEqual({ ok: true, value: null });
    expect(await deleteRecurring(DB, U, id(500))).toEqual({ ok: true, value: null });
    expect((await deleteRecurring(DB, OTHER, id(500))).ok).toBe(false);
  });

  it("removing a Review message twice is a success", async () => {
    await DB.prepare(
      `insert into captures (id, user_id, channel, content_hash, received_at, local_date, parser_id, parser_version, confidence, status, created_at, updated_at)
       values (?, ?, 'sms', 'h1', 1, '2026-12-10', 'p', 6, 0.2, 'pending', 1, 1)`,
    )
      .bind(id(600), U)
      .run();
    expect(await discardCapture(DB, U, id(600))).toBe(true);
    expect(await discardCapture(DB, U, id(600))).toBe(true);
    expect(await discardCapture(DB, OTHER, id(600))).toBe(false);
  });
});

describe("edits with a base updatedAt", () => {
  it("transactions: a stale base is a CONFLICT with the current row; the right base saves; a landed retry is ok", async () => {
    const created = await createTransaction(DB, U, tx(700));
    if (!created.ok) throw new Error("setup");
    const base = created.value.updatedAt;
    const fromPhone = await updateTransaction(DB, U, id(700), { amount: 900 }, base);
    expect(fromPhone.ok).toBe(true);
    // The web still holds the old copy.
    const fromWeb = await updateTransaction(DB, U, id(700), { amount: 1200 }, base);
    expect(fromWeb).toMatchObject({ ok: false, error: { kind: "CONFLICT", current: { amount: 900 } } });
    // The phone's retry of the edit that already landed.
    expect((await updateTransaction(DB, U, id(700), { amount: 900 }, base)).ok).toBe(true);
    // Without a base: last write wins, as before.
    expect(await updateTransaction(DB, U, id(700), { amount: 1300 })).toMatchObject({ ok: true, value: { amount: 1300 } });
  });

  it("accounts, categories, budgets and recurring answer CONFLICT with the current row", async () => {
    const acc = await updateAccount(DB, U, id(200), { name: "Purse" }, 1);
    expect(acc).toMatchObject({ ok: false, error: "CONFLICT", current: { id: id(200), name: "Wallet" } });

    const cat = await updateCategory(DB, U, id(300), { name: "Trips" }, 1);
    expect(cat).toMatchObject({ ok: false, error: "CONFLICT", current: { name: "Travel" } });

    const budget = await updateBudget(DB, U, id(400), { amount: 20_000 }, 1);
    expect(budget).toMatchObject({ ok: false, error: "NOT_FOUND" }); // deleted above
    await createBudget(DB, U, { id: id(400), categoryId: FOOD, month: "2026-12", amount: 10_000, alertPercent: 80, rollover: false, active: true } as never);
    expect(await updateBudget(DB, U, id(400), { amount: 20_000 }, 1)).toMatchObject({ ok: false, error: "CONFLICT", current: { amount: 10_000 } });

    const rec = await createRecurring(DB, U, { ...tx(800), every: 1, unit: "month", startDate: "2026-12-10", endDate: null, autoPost: false } as never);
    if (!rec.ok) throw new Error("setup");
    expect(await updateRecurring(DB, U, id(800), { amount: 2 }, 1)).toMatchObject({ ok: false, error: { kind: "CONFLICT", current: { amount: 500 } } });
    expect(await updateRecurring(DB, U, id(800), { amount: 2 }, rec.value.updatedAt)).toMatchObject({ ok: true, value: { amount: 2 } });
  });
});

describe("a change landing between the read and the write", () => {
  it("accounts: a based edit is a CONFLICT and nothing in its batch applies (not even the match digits)", async () => {
    const created = await createAccount(DB, U, { id: id(220), name: "Savings", type: "bank", openingBalance: 0, color: null, matchDigits: ["1111"] } as never);
    if (!created.ok) throw new Error("setup");
    const base = created.value.updatedAt;
    const racing = raceBeforeWrite(DB, () => DB.prepare("update accounts set name = 'Joint', updated_at = ? where id = ?").bind(base + 5, id(220)).run());
    const result = await updateAccount(racing, U, id(220), { name: "Mine", matchDigits: ["2222"] }, base);
    expect(result).toMatchObject({ ok: false, error: "CONFLICT", current: { name: "Joint", matchDigits: ["1111"] } });
    const digits = await DB.prepare("select digits from account_match_digits where account_id = ?").bind(id(220)).all<{ digits: string }>();
    expect(digits.results.map((d) => d.digits)).toEqual(["1111"]);
  });

  it("accounts: an edit racing a delete is NOT_FOUND and writes nothing", async () => {
    await createAccount(DB, U, { id: id(221), name: "Old", type: "bank", openingBalance: 0, color: null, matchDigits: [] } as never);
    const racing = raceBeforeWrite(DB, () => DB.prepare("update accounts set deleted_at = 1 where id = ?").bind(id(221)).run());
    expect(await updateAccount(racing, U, id(221), { matchDigits: ["3333"] })).toEqual({ ok: false, error: "NOT_FOUND" });
    const digits = await DB.prepare("select count(*) n from account_match_digits where account_id = ?").bind(id(221)).first<{ n: number }>();
    expect(digits!.n).toBe(0);
  });

  it("categories: a based edit is a CONFLICT carrying the row as it is now", async () => {
    const created = await createCategory(DB, U, { id: id(320), kind: "expense", name: "Pets", icon: "tag", color: "graphite" } as never);
    if (!created.ok) throw new Error("setup");
    const base = created.value.updatedAt;
    const racing = raceBeforeWrite(DB, () => DB.prepare("update categories set name = 'Dog', updated_at = ? where id = ?").bind((base ?? 0) + 5, id(320)).run());
    expect(await updateCategory(racing, U, id(320), { name: "Cat" }, base)).toMatchObject({ ok: false, error: "CONFLICT", current: { name: "Dog" } });
    const row = await DB.prepare("select name from categories where id = ?").bind(id(320)).first<{ name: string }>();
    expect(row!.name).toBe("Dog");
  });

  it("transactions: an edit without a base writes only its own fields, keeping another device's change to others", async () => {
    const created = await createTransaction(DB, U, tx(710));
    if (!created.ok) throw new Error("setup");
    const racing = raceBeforeWrite(DB, () => DB.prepare("update transactions set note = 'from the phone', updated_at = updated_at + 5 where id = ?").bind(id(710)).run());
    const result = await updateTransaction(racing, U, id(710), { amount: 777 });
    expect(result).toMatchObject({ ok: true, value: { amount: 777, note: "from the phone" } });
  });
});

describe("write rate limit", () => {
  it("counts writes per person in D1 and answers 429 with Retry-After past the limit; reads are not counted", async () => {
    const app = new Hono<{ Bindings: { DB: D1Database }; Variables: { user: { id: string } } }>();
    app.use("*", async (c, next) => {
      c.set("user", { id: c.req.header("x-user") ?? "" });
      await next();
    });
    app.use("*", limitWrites("sync") as never);
    app.all("*", (c) => c.json({ ok: true }));
    const send = (method: string, user = "limit-a") => app.request("/x", { method, headers: { "x-user": user } }, { DB });
    for (let i = 0; i < WRITE_LIMITS.sync.max; i++) expect((await send("POST")).status).toBe(200);
    const refused = await send("POST");
    expect(refused.status).toBe(429);
    expect(((await refused.json()) as { code: string }).code).toBe("RATE_LIMITED");
    const wait = Number(refused.headers.get("retry-after"));
    expect(wait).toBeGreaterThanOrEqual(1);
    expect(wait).toBeLessThanOrEqual(60);
    expect((await send("GET")).status).toBe(200);
    // Someone else has their own count.
    expect((await send("POST", "limit-b")).status).toBe(200);
  });
});
