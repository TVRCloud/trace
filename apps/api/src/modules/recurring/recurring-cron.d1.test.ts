import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { meter, raceBeforeWrite, startD1 } from "../../test/d1-harness";
import { updateAccount } from "../accounts/accounts.service";
import { CRON_FAILS_TO_BLOCK, CRON_QUERY_BUDGET, postDueSeries } from "./recurring.cron";
import { postNext, skipNext } from "./recurring.posting";
import { updateRecurring } from "./recurring.service";

// The recurring cron (ADR 0029) against a real local D1: due is judged in each
// owner's time zone inside the query, not-yet-due series are neither read nor
// touched, dead references block a series, and a run stays under D1 Free's
// per-invocation statement limit.

let DB: D1Database;
let dispose: () => Promise<void>;
const IN = "u-in"; // Asia/Kolkata, UTC+5:30
const LA = "u-la"; // America/Los_Angeles, UTC-8
const acc = (n: number) => `0195f3a0-0000-7000-8000-a000000000${String(n).padStart(2, "0")}`;
const cat = (n: number) => `0195f3a0-0000-7000-8000-c000000000${String(n).padStart(2, "0")}`;
const ser = (n: number) => `0195f3a0-0000-7000-8000-5${String(n).padStart(11, "0")}`;
// 20:00 UTC on 10 December: already the 11th in Kolkata, still the 10th in Los Angeles.
const NOW = new Date("2026-12-10T20:00:00Z");
const T0 = 1_000;

async function series(n: number, user: string, nextDue: string, over: { account?: string; unit?: string; start?: string } = {}) {
  const account = over.account ?? (user === IN ? acc(1) : acc(2));
  const category = user === IN ? cat(1) : cat(2);
  await DB.prepare(
    `insert into recurring_series (id, user_id, type, amount, account_id, category_id, every, unit, start_date, next_index, next_due, auto_post, created_at, updated_at)
     values (?, ?, 'expense', 1000, ?, ?, 1, ?, ?, 0, ?, 1, ?, ?)`,
  )
    .bind(ser(n), user, account, category, over.unit ?? "month", over.start ?? nextDue, nextDue, T0, T0)
    .run();
}

const row = (n: number) =>
  DB.prepare(
    "select next_due as nextDue, next_index as nextIndex, updated_at as updatedAt, blocked_reason as blocked, fail_count as fails from recurring_series where id = ?",
  )
    .bind(ser(n))
    .first<{ nextDue: string | null; nextIndex: number; updatedAt: number; blocked: string | null; fails: number }>();
const postedFor = async (n: number) =>
  (await DB.prepare("select recurring_date as d from transactions where recurring_id = ? order by d").bind(ser(n)).all<{ d: string }>()).results.map((r) => r.d);

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  const stmts = [];
  for (const [u, zone, a, c] of [[IN, "Asia/Kolkata", 1, 1], [LA, "America/Los_Angeles", 2, 2]] as const) {
    stmts.push(
      DB.prepare("insert into user (id, name, email) values (?, ?, ?)").bind(u, u, `${u}@example.com`),
      DB.prepare("insert into user_settings (user_id, timezone, updated_at) values (?, ?, 1)").bind(u, zone),
      DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Bank', 'bank', 1, 1)").bind(acc(a), u),
      DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', 'Bills', 1, 1)").bind(cat(c), u),
    );
  }
  stmts.push(DB.prepare("insert into accounts (id, user_id, name, type, archived_at, created_at, updated_at) values (?, ?, 'Old', 'bank', 1, 1, 1)").bind(acc(9), IN));
  await DB.batch(stmts);
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("postDueSeries", () => {
  it("posts in due order, judged in each owner's day, and leaves not-yet-due series untouched", async () => {
    await series(1, IN, "2026-12-11"); // due: it is the 11th in Kolkata
    await series(2, LA, "2026-12-11"); // not due: still the 10th in Los Angeles
    await series(3, LA, "2026-12-10"); // due
    await series(4, IN, "2026-12-01", { account: acc(9) }); // archived account: blocked
    await series(5, IN, "2026-10-01"); // three missed months, oldest first
    const m = meter(DB);
    const result = await postDueSeries(m.DB, NOW);
    expect(result).toMatchObject({ posted: 5, failed: 0, blocked: 1, series: 3 });
    expect(m.queries).toBe(result.queries);
    expect(await postedFor(1)).toEqual(["2026-12-11"]);
    expect(await postedFor(3)).toEqual(["2026-12-10"]);
    expect(await postedFor(5)).toEqual(["2026-10-01", "2026-11-01", "2026-12-01"]);
    expect((await row(5))?.nextDue).toBe("2027-01-01");
    // Not due: not posted and not written (its updated_at is as it was).
    expect(await postedFor(2)).toEqual([]);
    expect(await row(2)).toMatchObject({ nextDue: "2026-12-11", nextIndex: 0, updatedAt: T0, blocked: null });
    expect(await row(4)).toMatchObject({ blocked: "account", nextDue: "2026-12-01" });
  });

  it("a second run adds nothing and does not read blocked or not-yet-due series", async () => {
    const m = meter(DB);
    const again = await postDueSeries(m.DB, NOW);
    expect(again).toMatchObject({ posted: 0, blocked: 0, series: 0, failed: 0 });
    // Two reads, nothing written.
    expect(m.queries).toBe(2);
    expect(await postedFor(2)).toEqual([]);
  });

  it("restoring the account, or editing the series, unblocks it", async () => {
    await updateAccount(DB, IN, acc(9), { archived: false });
    expect((await row(4))?.blocked).toBeNull();
    await DB.prepare("update recurring_series set blocked_reason = 'failed' where id = ?").bind(ser(4)).run();
    const edited = await updateRecurring(DB, IN, ser(4), { note: "rent" });
    expect(edited.ok && edited.value.blocked).toBeNull();
    const result = await postDueSeries(DB, NOW);
    expect(result.posted).toBe(1);
    expect(await postedFor(4)).toEqual(["2026-12-01"]);
  });

  it("stays under D1 Free's per-invocation query limit with a large backlog, and the next run carries on", async () => {
    // 30 daily series, each 12 days behind: 360 occurrences. Each series is one batch (one query).
    for (let n = 10; n < 40; n++) await series(n, IN, "2026-11-28", { unit: "day" });
    const m = meter(DB);
    const first = await postDueSeries(m.DB, NOW);
    expect(m.queries).toBeLessThanOrEqual(CRON_QUERY_BUDGET);
    expect(first.posted).toBeGreaterThan(0);
    m.reset();
    const second = await postDueSeries(m.DB, NOW);
    expect(m.queries).toBeLessThanOrEqual(CRON_QUERY_BUDGET);
    expect(second.posted).toBeGreaterThan(0);
    // Oldest due first: the first series is caught up before later ones start.
    expect((await postedFor(10)).length).toBeGreaterThan(0);
  }, 30_000); // 360 occurrences on a real D1: the CI runner can take over 5 s.
});

describe("a change racing a post", () => {
  // Only the series each test makes is in the queue.
  const only = async (n: number, nextDue = "2026-11-01") => {
    await DB.prepare("update recurring_series set deleted_at = 1 where deleted_at is null").run();
    await series(n, IN, nextDue);
  };
  // Another device's skip or pause, landing between the post's read and its write.
  const skip = (n: number) => () => skipNext(DB, IN, ser(n));
  const pause = (n: number) => () => updateRecurring(DB, IN, ser(n), { paused: true });

  it("the cron posts nothing when a skip lands first, and does not count it as a failure", async () => {
    await only(50);
    const result = await postDueSeries(raceBeforeWrite(DB, skip(50)), NOW);
    expect(result).toMatchObject({ posted: 0, failed: 0, blocked: 0 });
    expect(await postedFor(50)).toEqual([]);
    // Moved on once, by the skip only.
    expect(await row(50)).toMatchObject({ nextIndex: 1, nextDue: "2026-12-01", blocked: null, fails: 0 });
  });

  it("the cron posts nothing when a pause lands first", async () => {
    await only(51);
    const result = await postDueSeries(raceBeforeWrite(DB, pause(51)), NOW);
    expect(result).toMatchObject({ posted: 0, failed: 0 });
    expect(await postedFor(51)).toEqual([]);
    expect(await row(51)).toMatchObject({ nextIndex: 0, nextDue: "2026-11-01" });
  });

  it("a tap on Add racing a skip is a CONFLICT with the series as it is now, and posts nothing", async () => {
    await only(52);
    const result = await postNext(raceBeforeWrite(DB, skip(52)), IN, ser(52));
    expect(result).toMatchObject({ ok: false, error: { kind: "CONFLICT", current: { nextDue: "2026-12-01" } } });
    expect(await postedFor(52)).toEqual([]);
  });

  it("a tap on Add racing a pause posts nothing", async () => {
    await only(53);
    const result = await postNext(raceBeforeWrite(DB, pause(53)), IN, ser(53));
    expect(result).toMatchObject({ ok: false, error: { kind: "CONFLICT", current: { paused: true } } });
    expect(await postedFor(53)).toEqual([]);
    expect((await row(53))?.nextIndex).toBe(0);
  });

  it("a tap on Add with nothing racing posts and moves on", async () => {
    await only(54);
    const result = await postNext(DB, IN, ser(54));
    expect(result).toMatchObject({ ok: true, value: { transaction: { localDate: "2026-11-01" }, series: { nextDue: "2026-12-01" } } });
    expect(await postedFor(54)).toEqual(["2026-11-01"]);
  });
});

describe("failed posts", () => {
  // A D1 binding whose batches fail (a network blip, an overloaded database); reads still work.
  const broken = (db: D1Database) =>
    new Proxy(db, {
      get(target, key) {
        if (key === "batch") return () => Promise.reject(new Error("D1_ERROR: Network connection lost."));
        const value = Reflect.get(target, key) as unknown;
        return typeof value === "function" ? (value as (...a: unknown[]) => unknown).bind(target) : value;
      },
    });

  it(`block a series only after ${CRON_FAILS_TO_BLOCK} in a row, and a post that lands resets the count`, async () => {
    await DB.prepare("update recurring_series set deleted_at = 1 where deleted_at is null").run();
    await series(60, IN, "2026-11-01");
    expect(await postDueSeries(broken(DB), NOW)).toMatchObject({ failed: 1, blocked: 0 });
    expect(await row(60)).toMatchObject({ fails: 1, blocked: null, updatedAt: T0 });
    // A post that lands resets it.
    expect((await postDueSeries(DB, NOW)).posted).toBe(2);
    expect(await row(60)).toMatchObject({ fails: 0, blocked: null });

    await series(61, IN, "2026-11-01");
    for (let i = 1; i < CRON_FAILS_TO_BLOCK; i++) {
      expect(await postDueSeries(broken(DB), NOW)).toMatchObject({ failed: 1, blocked: 0 });
      expect(await row(61)).toMatchObject({ fails: i, blocked: null });
    }
    expect(await postDueSeries(broken(DB), NOW)).toMatchObject({ failed: 1, blocked: 1 });
    expect(await row(61)).toMatchObject({ fails: CRON_FAILS_TO_BLOCK, blocked: "failed" });
    // Blocked: out of the queue, so the next run does not touch it.
    expect(await postDueSeries(broken(DB), NOW)).toMatchObject({ failed: 0, blocked: 0 });
    // An edit clears the block and the count.
    await updateRecurring(DB, IN, ser(61), { note: "fixed" });
    expect(await row(61)).toMatchObject({ fails: 0, blocked: null });
  });
});
