import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { meter, raceBeforeWrite, startD1 } from "../../test/d1-harness";
import { createBudget, deleteBudget, listBudgets } from "./budgets.service";

// A budget repeats until it is ended (ADR 0035), against a real local D1: the person's current month, when empty,
// copies the latest earlier month's live budgets once, across a year boundary; a month whose budgets were deleted
// stays empty; a past or future month is never written. `at` is "now" in the middle of a month (UTC).

const at = (month: string) => Date.parse(`${month}-15T00:00:00Z`);

let DB: D1Database;
let dispose: () => Promise<void>;
const U = "u1";
const OTHER = "u2";
const uuid = (n: number) => `0195f3a0-0000-7000-8000-${String(n).padStart(12, "0")}`;
const FOOD = uuid(1);
const FUN = uuid(2);
const OLD = uuid(3);
const GONE = uuid(4);
const RENT = uuid(5);
const THEIRS = uuid(6);
const BANK = uuid(7);

let next = 100;
async function budget(user: string, categoryId: string, month: string, over: { amount?: number; rollover?: boolean; active?: boolean; deleted?: boolean } = {}) {
  const id = uuid((next += 1));
  await DB.prepare(
    "insert into budgets (id, user_id, category_id, month, amount, alert_percent, rollover, active, deleted_at, created_at, updated_at) values (?, ?, ?, ?, ?, 90, ?, ?, ?, 1, 1)",
  )
    .bind(id, user, categoryId, month, over.amount ?? 500000, over.rollover ? 1 : 0, over.active === false ? 0 : 1, over.deleted ? 1 : null)
    .run();
  return id;
}
const rowsOf = async (month: string, user = U) =>
  (await DB.prepare("select id, category_id, deleted_at from budgets where user_id = ? and month = ?").bind(user, month).all<{ id: string; category_id: string; deleted_at: number | null }>()).results;

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  const now = Date.now();
  const category = (id: string, user: string, name: string, archived = false, deleted = false) =>
    DB.prepare("insert into categories (id, user_id, kind, name, archived_at, deleted_at, created_at, updated_at) values (?, ?, 'expense', ?, ?, ?, ?, ?)").bind(
      id,
      user,
      name,
      archived ? now : null,
      deleted ? now : null,
      now,
      now,
    );
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, 'u1', 'u1@example.com')").bind(U),
    DB.prepare("insert into user (id, name, email) values (?, 'u2', 'u2@example.com')").bind(OTHER),
    category(FOOD, U, "Food"),
    category(FUN, U, "Fun"),
    category(OLD, U, "Old", true),
    category(GONE, U, "Gone", false, true),
    category(RENT, U, "Rent"),
    category(THEIRS, OTHER, "Theirs"),
    DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Bank', 'bank', ?, ?)").bind(BANK, U, now, now),
    // ₹1,000 of food in December 2025: rollover carries the ₹4,000 left into January.
    DB.prepare(
      "insert into transactions (id, user_id, type, amount, account_id, category_id, occurred_at, local_date, created_at, updated_at) values (?, ?, 'expense', 100000, ?, ?, 1, '2025-12-20', 1, 1)",
    ).bind(uuid(99), U, BANK, FOOD),
  ]);
  await budget(U, FOOD, "2025-12", { rollover: true });
  await budget(U, FUN, "2025-12", { amount: 200000, active: false });
  await budget(U, OLD, "2025-12");
  await budget(U, GONE, "2025-12");
  await budget(U, RENT, "2025-12", { deleted: true });
  // An older month is never the source while a newer one exists.
  await budget(U, RENT, "2025-11");
  await budget(OTHER, THEIRS, "2025-12");
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("budgets carry into the next month", () => {
  it("December's live budgets repeat into January: categories still in use only, settings kept, rollover works", async () => {
    const m = meter(DB);
    const jan = await listBudgets(m.DB, U, "2026-01", at("2026-01"));
    const byCategory = Object.fromEntries(jan.budgets.map((b) => [b.categoryId, b]));
    expect(Object.keys(byCategory).sort()).toEqual([FOOD, FUN].sort());
    expect(byCategory[FOOD]).toMatchObject({ month: "2026-01", amount: 500000, alertPercent: 90, rollover: true, active: true, carried: 400000, limit: 900000, spent: 0 });
    expect(byCategory[FUN]).toMatchObject({ amount: 200000, active: false, rollover: false, carried: 0 });
    // Four reads (as before), one read batch for the source, one write batch with the read-back.
    expect(m.queries).toBe(6);
    expect(await rowsOf("2026-01", OTHER)).toEqual([]);
  });

  it("is done once: reading the month again makes no new rows", async () => {
    const before = (await rowsOf("2026-01")).map((r) => r.id).sort();
    const m = meter(DB);
    const again = await listBudgets(m.DB, U, "2026-01", at("2026-01"));
    expect(again.budgets.map((b) => b.id).sort()).toEqual(before);
    expect(m.queries).toBe(4);
    expect(await rowsOf("2026-01")).toHaveLength(2);
  });

  it("two reads at once copy each budget once (the unique index)", async () => {
    const [a, b] = await Promise.all([listBudgets(DB, U, "2026-02", at("2026-02")), listBudgets(DB, U, "2026-02", at("2026-02"))]);
    expect(a.budgets).toHaveLength(2);
    expect(b.budgets.map((x) => x.id).sort()).toEqual(a.budgets.map((x) => x.id).sort());
    expect(await rowsOf("2026-02")).toHaveLength(2);
  });

  it("deleting a budget ends it: the next month leaves it out", async () => {
    const feb = await listBudgets(DB, U, "2026-02", at("2026-02"));
    const fun = feb.budgets.find((b) => b.categoryId === FUN)!;
    expect(await deleteBudget(DB, U, fun.id)).toEqual({ ok: true, value: null });
    const mar = await listBudgets(DB, U, "2026-03", at("2026-03"));
    expect(mar.budgets.map((b) => b.categoryId)).toEqual([FOOD]);
  });

  it("a month whose budgets were all deleted stays empty, and so do the months after it", async () => {
    const apr = await listBudgets(DB, U, "2026-04", at("2026-04"));
    for (const b of apr.budgets) await deleteBudget(DB, U, b.id);
    expect((await listBudgets(DB, U, "2026-04", at("2026-04"))).budgets).toEqual([]);
    expect((await listBudgets(DB, U, "2026-06", at("2026-06"))).budgets).toEqual([]);
    expect(await rowsOf("2026-06")).toEqual([]);
  });

  it("a budget created in a month that comes after ended ones repeats again from there", async () => {
    must(await createBudget(DB, U, { id: uuid(700), categoryId: RENT, month: "2026-07", amount: 900000, alertPercent: 80, rollover: false, active: true }));
    const aug = await listBudgets(DB, U, "2026-08", at("2026-08"));
    expect(aug.budgets.map((b) => [b.categoryId, b.amount])).toEqual([[RENT, 900000]]);
  });

  it("never writes a past or a future month: browsing an empty one leaves it empty", async () => {
    await budget(U, FOOD, "2026-09");
    const now = at("2026-11");
    // October is past (November is current), December is to come: both empty, nothing written.
    expect((await listBudgets(DB, U, "2026-10", now)).budgets).toEqual([]);
    expect((await listBudgets(DB, U, "2026-12", now)).budgets).toEqual([]);
    expect((await listBudgets(DB, U, "2099-01", now)).budgets).toEqual([]);
    expect(await rowsOf("2026-10")).toEqual([]);
    expect(await rowsOf("2026-12")).toEqual([]);
    expect(await rowsOf("2099-01")).toEqual([]);
    // November, the current month, is filled from September (the latest month with rows).
    expect((await listBudgets(DB, U, "2026-11", now)).budgets.map((b) => b.categoryId)).toEqual([FOOD]);
  });

  it("uses the person's time zone for the current month", async () => {
    await DB.prepare("insert into user_settings (user_id, timezone, updated_at) values (?, 'America/New_York', 1)").bind(OTHER).run();
    // 1 January 02:00 UTC is still 31 December in New York: January is not their current month yet.
    expect((await listBudgets(DB, OTHER, "2026-01", Date.parse("2026-01-01T02:00:00Z"))).budgets).toEqual([]);
    expect(await rowsOf("2026-01", OTHER)).toEqual([]);
    expect((await listBudgets(DB, OTHER, "2026-01", Date.parse("2026-01-01T06:00:00Z"))).budgets.map((b) => b.categoryId)).toEqual([THEIRS]);
  });

  it("a row written for the month between the read and the write (a delete elsewhere) stops the copy: nothing written", async () => {
    await budget(U, FOOD, "2027-03");
    const raced = raceBeforeWrite(DB, () => budget(U, FOOD, "2027-04", { deleted: true }));
    expect((await listBudgets(raced, U, "2027-04", at("2027-04"))).budgets).toEqual([]);
    expect((await rowsOf("2027-04")).map((r) => r.deleted_at !== null)).toEqual([true]);
  });

});

function must<T>(r: { ok: boolean; value?: T }) {
  if (!r.ok) throw new Error("expected ok");
  return r.value;
}

describe("Undo of a deleted budget", () => {
  it("is EXISTS (409), not a 500, when another budget took its category and month since", async () => {
    const input = (id: string) => ({ id, categoryId: RENT, month: "2026-10", amount: 100000, alertPercent: 90, rollover: false, active: true });
    const first = uuid(7001);
    expect(await createBudget(DB, U, input(first))).toMatchObject({ ok: true });
    expect(await deleteBudget(DB, U, first)).toMatchObject({ ok: true });
    expect(await createBudget(DB, U, input(uuid(7002)))).toMatchObject({ ok: true });
    expect(await createBudget(DB, U, input(first))).toEqual({ ok: false, error: "EXISTS" });
  });
});
