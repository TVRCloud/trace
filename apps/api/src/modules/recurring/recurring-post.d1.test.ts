import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { raceBeforeWrite, startD1 } from "../../test/d1-harness";
import { postNext, skipNext } from "./recurring.posting";

// Post is retry-safe with the occurrence date, like skip (ADR 0032), on a real local D1.

let DB: D1Database;
let dispose: () => Promise<void>;
const U = "u1";
const ACC = "0195f3a0-0000-7000-8000-a00000000001";
const CAT = "0195f3a0-0000-7000-8000-c00000000001";
const SER = "0195f3a0-0000-7000-8000-510000000001";
const SER2 = "0195f3a0-0000-7000-8000-510000000002";
const SER3 = "0195f3a0-0000-7000-8000-510000000003";

const series = (id: string) =>
  DB.prepare(
    `insert into recurring_series (id, user_id, type, amount, account_id, category_id, every, unit, start_date, end_date, next_index, next_due, auto_post, created_at, updated_at)
     values (?, ?, 'expense', 1000, ?, ?, 1, 'month', '2026-10-05', '2027-06-05', 0, '2026-10-05', 0, 1, 1)`,
  ).bind(id, U, ACC, CAT);
const count = async (id: string) =>
  (await DB.prepare("select count(*) as n from transactions where recurring_id = ?").bind(id).first<{ n: number }>())!.n;

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, 'u1', 'u1@example.com')").bind(U),
    DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Bank', 'bank', 1, 1)").bind(ACC, U),
    DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', 'Bills', 1, 1)").bind(CAT, U),
    series(SER),
    series(SER2),
    series(SER3),
  ]);
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("postNext with an occurrence", () => {
  it("posts once however many times the same date is sent, and answers the existing transaction", async () => {
    const first = await postNext(DB, U, SER, "2026-10-05");
    expect(first).toMatchObject({ ok: true, value: { transaction: { localDate: "2026-10-05" }, series: { nextDue: "2026-11-05" } } });
    const id = first.ok ? first.value.transaction?.id : null;
    for (let i = 0; i < 3; i++) {
      const again = await postNext(DB, U, SER, "2026-10-05");
      expect(again).toMatchObject({ ok: true, value: { transaction: { id }, series: { nextDue: "2026-11-05" } } });
    }
    expect(await count(SER)).toBe(1);
  });

  it("posts the next one when the date is the new next occurrence", async () => {
    expect(await postNext(DB, U, SER, "2026-11-05")).toMatchObject({ ok: true, value: { series: { nextDue: "2026-12-05" } } });
    expect(await count(SER)).toBe(2);
  });

  it("a date that was skipped is a CONFLICT, not a post", async () => {
    expect(await skipNext(DB, U, SER2, "2026-10-05")).toMatchObject({ ok: true });
    expect(await postNext(DB, U, SER2, "2026-10-05")).toMatchObject({ ok: false, error: { kind: "CONFLICT", current: { nextDue: "2026-11-05" } } });
    expect(await count(SER2)).toBe(0);
  });

  it("a series behind the date is a CONFLICT; someone else's is not found", async () => {
    expect(await postNext(DB, U, SER2, "2027-01-05")).toMatchObject({ ok: false, error: { kind: "CONFLICT" } });
    expect(await postNext(DB, "someone", SER2, "2026-11-05")).toMatchObject({ ok: false, error: { kind: "NOT_FOUND" } });
    expect(await count(SER2)).toBe(0);
  });

  it("two tries in flight: the one that loses the race gets the winner's transaction, not a conflict", async () => {
    const won: { result?: Awaited<ReturnType<typeof postNext>> } = {};
    // The other try lands between this one's read and its write batch.
    const raced = raceBeforeWrite(DB, async () => {
      won.result = await postNext(DB, U, SER3, "2026-10-05");
    });
    const loser = await postNext(raced, U, SER3, "2026-10-05");
    const winner = won.result!;
    expect(winner).toMatchObject({ ok: true });
    const id = winner.ok ? winner.value.transaction?.id : null;
    expect(loser).toMatchObject({ ok: true, value: { transaction: { id }, series: { nextDue: "2026-11-05" } } });
    expect(await count(SER3)).toBe(1);
  });

  it("without a date it still posts whatever is next (old app builds)", async () => {
    expect(await postNext(DB, U, SER2)).toMatchObject({ ok: true, value: { transaction: { localDate: "2026-11-05" } } });
  });
});
