import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { startD1 } from "../../test/d1-harness";
import { createNotifications } from "./notifications.cron";

// Review fixes for the notifications cron (ADR 0038): a switched-off level does not eat budget slots, a budget edit
// wakes an idle person, one failing kind does not drop the others, the prune sweeps the table in turns and keeps
// unread rows longer, and a bill's free-text name never carries an amount.

let DB: D1Database;
let dispose: () => Promise<void>;
// 04:00 UTC on Fri 11 Dec 2026: 09:30 Friday in Kolkata.
const NOW = new Date("2026-12-11T04:00:00Z");
const RECENT = NOW.getTime() - 3_600_000;
const DAY = 86_400_000;
const run = (sql: string, ...v: unknown[]) => DB.prepare(sql).bind(...v).run();
const keys = async (user: string) => (await DB.prepare("select dedupe_key from notifications where user_id = ? order by dedupe_key").bind(user).all<{ dedupe_key: string }>()).results.map((r) => r.dedupe_key);

async function person(u: string, categories = 1) {
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, ?, ?)").bind(u, u, `${u}@example.com`),
    DB.prepare("insert into user_settings (user_id, timezone, week_starts_on, updated_at) values (?, 'Asia/Kolkata', 2, 1)").bind(u),
    DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Bank', 'bank', 1, 1)").bind(`acc-${u}`, u),
    ...Array.from({ length: categories }, (_, k) => DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', ?, 1, 1)").bind(`${u}-c${k}`, u, k === 0 ? "Food" : `Cat ${k}`)),
  ]);
}
const spend = (u: string, k: number, amount: number, updatedAt = RECENT) =>
  run(
    `insert into transactions (id, user_id, type, amount, account_id, category_id, occurred_at, local_date, created_at, updated_at) values (?, ?, 'expense', ?, ?, ?, 1, '2026-12-05', 1, ?)`,
    `tx-${u}-${k}`, u, amount, `acc-${u}`, `${u}-c${k}`, updatedAt,
  );
const budget = (u: string, k: number, amount: number, updatedAt = 1) =>
  run("insert into budgets (id, user_id, category_id, month, amount, alert_percent, rollover, active, created_at, updated_at) values (?, ?, ?, '2026-12', ?, 80, 0, 1, 1, ?)", `b-${u}-${k}`, u, `${u}-c${k}`, amount, updatedAt);

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
}, 60_000);
afterAll(async () => {
  await dispose?.();
});

describe("budgets", () => {
  it("a switched-off level does not use up the slots: 65 over budgets with over alerts off leave room for another person's near budget", async () => {
    await person("a-off", 65);
    await run("insert into notification_settings (user_id, budget_over, updated_at) values ('a-off', 0, 1)");
    for (let k = 0; k < 65; k++) {
      await budget("a-off", k, 1_000);
      await spend("a-off", k, 2_000);
    }
    await person("b-near");
    await budget("b-near", 0, 10_000);
    await spend("b-near", 0, 8_500);
    const result = await createNotifications(DB, NOW);
    expect(await keys("b-near")).toEqual(["budget:b-b-near-0:2026-12:near"]);
    expect(await keys("a-off")).toEqual([]);
    expect(result.created).toBe(1);
  });

  it("an idle person is skipped until a budget of theirs is created or edited", async () => {
    await person("c-idle");
    await spend("c-idle", 0, 9_000, 1_000); // old spending, long ago
    await budget("c-idle", 0, 10_000, 1_000); // budget made long ago, at 90%
    expect((await createNotifications(DB, NOW)).created).toBe(0);
    await run("update budgets set amount = 10_000, updated_at = ? where id = 'b-c-idle-0'", RECENT); // edited an hour ago
    expect((await createNotifications(DB, NOW)).created).toBe(1);
    expect(await keys("c-idle")).toEqual(["budget:b-c-idle-0:2026-12:near"]);
  });
});

describe("one failing kind", () => {
  it("is logged and skipped while the other kinds are still made", async () => {
    await person("d-both");
    await budget("d-both", 0, 10_000);
    await spend("d-both", 0, 8_500);
    await run(
      `insert into recurring_series (id, user_id, type, amount, account_id, category_id, payee, every, unit, start_date, next_index, next_due, auto_post, created_at, updated_at)
       values ('s-d', 'd-both', 'expense', 1000, 'acc-d-both', 'd-both-c0', 'Rent', 1, 'month', '2026-12-01', 0, '2026-12-12', 0, 1, 1)`,
    );
    const failing = new Proxy(DB, {
      get(target, key) {
        const v = Reflect.get(target, key) as unknown;
        if (key !== "prepare") return typeof v === "function" ? (v as (...a: unknown[]) => unknown).bind(target) : v;
        return (sql: string) => {
          const stmt = target.prepare(sql);
          if (!/from recurring_series/.test(sql)) return stmt;
          return { bind: () => ({ all: () => Promise.reject(new Error("forced failure")) }) };
        };
      },
    });
    const result = await createNotifications(failing, NOW);
    expect(await keys("d-both")).toEqual(["budget:b-d-both-0:2026-12:near"]);
    expect(result.created).toBe(1);
    // The next healthy run makes the bill.
    expect((await createNotifications(DB, NOW)).created).toBe(1);
    expect(await keys("d-both")).toEqual(["bill:s-d:2026-12-12:t-1", "budget:b-d-both-0:2026-12:near"]);
  });
});

describe("prune", () => {
  const row = (id: string, user: string, ageDays: number, over: { read?: boolean; deleted?: boolean } = {}) =>
    run(
      "insert into notifications (id, user_id, kind, dedupe_key, title, body, link, created_at, read_at, deleted_at) values (?, ?, 'review_digest', ?, 't', 'b', '/review', ?, ?, ?)",
      id, user, `k-${id}`, NOW.getTime() - ageDays * DAY, over.read ? 1 : null, over.deleted ? 1 : null,
    );
  const left = async () => (await DB.prepare("select id from notifications where id like 'p-%' order by id").all<{ id: string }>()).results.map((r) => r.id);

  it("removes read rows older than 90 days and unread rows older than 180, for a person who gets no new row", async () => {
    await person("e-quiet");
    await row("p-read-old", "e-quiet", 100, { read: true });
    await row("p-deleted-old", "e-quiet", 100, { deleted: true });
    await row("p-unread-100", "e-quiet", 100);
    await row("p-unread-200", "e-quiet", 200);
    await row("p-read-10", "e-quiet", 10, { read: true });
    await createNotifications(DB, NOW);
    expect(await left()).toEqual(["p-read-10", "p-unread-100"]);
  });

  it("sweeps a big table in windows: each run does a bounded part, and a few runs clear it", async () => {
    await run(
      `with recursive n(i) as (select 0 union all select i + 1 from n where i < 1199)
       insert into notifications (id, user_id, kind, dedupe_key, title, body, link, created_at, read_at)
       select 'p-bulk' || i, 'e-quiet', 'review_digest', 'bulk' || i, 't', 'b', '/review', ?, 1 from n`,
      NOW.getTime() - 120 * DAY,
    );
    const count = async () => (await DB.prepare("select count(*) n from notifications where id like 'p-bulk%'").first<{ n: number }>())?.n ?? 0;
    await createNotifications(DB, NOW);
    const afterOne = await count();
    expect(afterOne).toBeGreaterThan(0); // one run does not clear 1,200 rows
    expect(afterOne).toBeGreaterThanOrEqual(1200 - 400);
    for (let i = 1; i <= 8 && (await count()) > 0; i++) await createNotifications(DB, new Date(NOW.getTime() + i * 1_800_000));
    expect(await count()).toBe(0);
  });
});

describe("bill titles", () => {
  it("never carry an amount from the payee or note; an all-numbers payee falls back to the next name", async () => {
    await person("f-bills", 3);
    const bill = (id: string, payee: string | null, note: string | null, cat: number) =>
      run(
        `insert into recurring_series (id, user_id, type, amount, account_id, category_id, payee, note, every, unit, start_date, next_index, next_due, auto_post, created_at, updated_at)
         values (?, 'f-bills', 'expense', 1000, 'acc-f-bills', ?, ?, ?, 1, 'month', '2026-12-01', 0, '2026-12-12', 0, 1, 1)`,
        id, `f-bills-c${cat}`, payee, note,
      );
    await bill("s-f1", "Rent ₹15,000 acct 4242", null, 0);
    await bill("s-f2", "50000", null, 1);
    await bill("s-f3", null, "Pay Rs. 1200 now", 2);
    await createNotifications(DB, NOW);
    const titles = (await DB.prepare("select dedupe_key, title, body from notifications where user_id = 'f-bills' order by dedupe_key").all<{ dedupe_key: string; title: string; body: string }>()).results;
    expect(titles.map((t) => t.title)).toEqual(["Rent acct is due tomorrow", "Cat 1 is due tomorrow", "Pay now is due tomorrow"]);
    for (const t of titles) expect(`${t.title} ${t.body}`).not.toMatch(/\d{3,}|[₹$€£¥]/);
  });
});
