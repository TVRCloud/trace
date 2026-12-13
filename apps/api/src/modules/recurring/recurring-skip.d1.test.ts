import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { startD1 } from "../../test/d1-harness";
import { skipNext } from "./recurring.posting";

// Skip is retry-safe with the occurrence date (ADR 0032) on a real local D1.

let DB: D1Database;
let dispose: () => Promise<void>;
const U = "u1";
const ACC = "0195f3a0-0000-7000-8000-a00000000001";
const CAT = "0195f3a0-0000-7000-8000-c00000000001";
const SER = "0195f3a0-0000-7000-8000-500000000001";

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, 'u1', 'u1@example.com')").bind(U),
    DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Bank', 'bank', 1, 1)").bind(ACC, U),
    DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', 'Bills', 1, 1)").bind(CAT, U),
    DB.prepare(
      `insert into recurring_series (id, user_id, type, amount, account_id, category_id, every, unit, start_date, end_date, next_index, next_due, auto_post, created_at, updated_at)
       values (?, ?, 'expense', 1000, ?, ?, 1, 'month', '2026-12-05', '2027-02-05', 0, '2026-12-05', 0, 1, 1)`,
    ).bind(SER, U, ACC, CAT),
  ]);
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("skipNext with an occurrence", () => {
  it("skips once however many times it is sent", async () => {
    const first = await skipNext(DB, U, SER, "2026-12-05");
    expect(first).toMatchObject({ ok: true, value: { nextDue: "2027-01-05" } });
    for (let i = 0; i < 3; i++) expect(await skipNext(DB, U, SER, "2026-12-05")).toMatchObject({ ok: true, value: { nextDue: "2027-01-05" } });
  });

  it("skips the next one when the date is the new next occurrence, and a retry after the series ended is a success", async () => {
    expect(await skipNext(DB, U, SER, "2027-01-05")).toMatchObject({ ok: true, value: { nextDue: "2027-02-05" } });
    expect(await skipNext(DB, U, SER, "2027-02-05")).toMatchObject({ ok: true, value: { nextDue: null } });
    expect(await skipNext(DB, U, SER, "2027-02-05")).toMatchObject({ ok: true, value: { nextDue: null } });
  });

  it("without a date it still skips whatever is next, and an ended series is ENDED", async () => {
    expect(await skipNext(DB, U, SER)).toMatchObject({ ok: false, error: { kind: "ENDED" } });
  });

  it("a series behind the date is a CONFLICT with the current series; someone else's is not found", async () => {
    expect(await skipNext(DB, "someone", SER, "2026-12-05")).toMatchObject({ ok: false, error: { kind: "NOT_FOUND" } });
    await DB.prepare("update recurring_series set next_due = '2026-11-01', next_index = 0 where id = ?").bind(SER).run();
    expect(await skipNext(DB, U, SER, "2026-12-05")).toMatchObject({ ok: false, error: { kind: "CONFLICT", current: { nextDue: "2026-11-01" } } });
  });

  it("a date that was posted, or that the end date now cuts off, is a CONFLICT and not a skip", async () => {
    const S2 = "0195f3a0-0000-7000-8000-500000000002";
    await DB.prepare(
      `insert into recurring_series (id, user_id, type, amount, account_id, category_id, every, unit, start_date, end_date, next_index, next_due, auto_post, created_at, updated_at)
       values (?, ?, 'expense', 1000, ?, ?, 1, 'month', '2026-12-05', '2027-06-05', 1, '2027-01-05', 0, 1, 1)`,
    ).bind(S2, U, ACC, CAT).run();
    await DB.prepare(
      `insert into transactions (id, user_id, type, amount, account_id, category_id, occurred_at, local_date, source, recurring_id, recurring_date, created_at, updated_at)
       values ('0195f3a0-0000-7000-8000-700000000001', ?, 'expense', 1000, ?, ?, 1, '2026-12-05', 'manual', ?, '2026-12-05', 1, 1)`,
    ).bind(U, ACC, CAT, S2).run();
    expect(await skipNext(DB, U, S2, "2026-12-05")).toMatchObject({ ok: false, error: { kind: "CONFLICT", current: { nextDue: "2027-01-05" } } });
    await DB.prepare("update recurring_series set end_date = '2026-12-31', next_due = null where id = ?").bind(S2).run();
    expect(await skipNext(DB, U, S2, "2027-01-05")).toMatchObject({ ok: false, error: { kind: "CONFLICT", current: { nextDue: null } } });
  });
});
