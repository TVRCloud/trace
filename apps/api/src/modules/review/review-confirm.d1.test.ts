import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { raceBeforeWrite, startD1 } from "../../test/d1-harness";
import { confirm, confirmAll } from "./review.service";

// Confirm answers the confirmed row, files the remembered rule in the same batch, and confirm-all names the rows.

let DB: D1Database;
let dispose: () => Promise<void>;
const U = "u1";
const uuid = (n: number) => `0195f3a0-0000-7000-8000-${String(n).padStart(12, "0")}`;
const ACC = uuid(1);
const CAT = uuid(2);

const tx = (n: number, payee: string) =>
  DB.prepare(
    `insert into transactions (id, user_id, type, amount, account_id, category_id, occurred_at, local_date, payee, source, review_status, created_at, updated_at)
     values (?, ?, 'expense', 5000, ?, ?, 1, '2026-12-01', ?, 'sms', 'unreviewed', 1, 1)`,
  ).bind(uuid(n), U, ACC, CAT, payee);

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, 'u1', 'u1@example.com')").bind(U),
    DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Bank', 'bank', 1, 1)").bind(ACC, U),
    DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', 'Food', 1, 1)").bind(CAT, U),
    tx(10, "Swiggy  Order"),
    tx(11, "Zomato"),
    tx(12, "Blinkit"),
  ]);
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("confirm", () => {
  it("answers the confirmed row with a new updatedAt, and files the rule with it", async () => {
    const row = await confirm(DB, U, uuid(10), true);
    expect(row).toMatchObject({ id: uuid(10), reviewStatus: "confirmed" });
    expect(row!.updatedAt).toBeGreaterThan(1);
    const rules = (await DB.prepare("select match, category_id from category_rules where user_id = ?").bind(U).all()).results;
    expect(rules).toEqual([{ match: "swiggy order", category_id: CAT }]);
  });

  it("without remember it files no rule; confirming again, a missing or someone else's row", async () => {
    expect(await confirm(DB, U, uuid(11), false)).toMatchObject({ reviewStatus: "confirmed" });
    expect((await DB.prepare("select count(*) as n from category_rules").first<{ n: number }>())!.n).toBe(1);
    expect(await confirm(DB, U, uuid(11), true)).toMatchObject({ reviewStatus: "confirmed" });
    expect(await confirm(DB, U, uuid(99), true)).toBeNull();
    expect(await confirm(DB, "someone", uuid(12), true)).toBeNull();
  });
});

describe("confirm with remember under a concurrent change", () => {
  it("files no rule for a row deleted, or whose payee changed, between the read and the write", async () => {
    await DB.batch([tx(20, "Dunzo"), tx(21, "Ola")]);
    const before = (await DB.prepare("select count(*) as n from category_rules").first<{ n: number }>())!.n;
    const deleted = raceBeforeWrite(DB, async () => void (await DB.prepare("update transactions set deleted_at = 5 where id = ?").bind(uuid(20)).run()));
    expect(await confirm(deleted, U, uuid(20), true)).toBeNull();
    const renamed = raceBeforeWrite(DB, async () => void (await DB.prepare("update transactions set payee = 'Uber' where id = ?").bind(uuid(21)).run()));
    expect(await confirm(renamed, U, uuid(21), true)).toMatchObject({ reviewStatus: "confirmed" });
    expect((await DB.prepare("select count(*) as n from category_rules").first<{ n: number }>())!.n).toBe(before);
  });

  it("takes the category as it is at write time", async () => {
    const CAT2 = uuid(3);
    await DB.batch([DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', 'Taxi', 1, 1)").bind(CAT2, U), tx(22, "Rapido")]);
    const moved = raceBeforeWrite(DB, async () => void (await DB.prepare("update transactions set category_id = ? where id = ?").bind(CAT2, uuid(22)).run()));
    await confirm(moved, U, uuid(22), true);
    expect(await DB.prepare("select category_id from category_rules where match = 'rapido'").first<{ category_id: string }>()).toEqual({ category_id: CAT2 });
  });
});

describe("confirmAll", () => {
  it("names the rows it confirmed", async () => {
    expect(await confirmAll(DB, U)).toEqual([uuid(12)]);
    expect(await confirmAll(DB, U)).toEqual([]);
  });
});
