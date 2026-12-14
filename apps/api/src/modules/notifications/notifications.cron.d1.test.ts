import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { meter, startD1 } from "../../test/d1-harness";
import { NOTIFY_QUERY_BUDGET, createNotifications } from "./notifications.cron";
import { removeNotification } from "./notifications.service";

// The notifications cron (ADR 0038) against a real local D1: due is judged in each owner's own day and hour, nothing is
// made twice (a later run, an overlapping run, a deleted row), and a run stays far under D1 Free's per-invocation limit.

let DB: D1Database;
let dispose: () => Promise<void>;
const IN = "c-in"; // Asia/Kolkata, week starts Friday
const LA = "c-la"; // America/Los_Angeles, week starts Thursday
const OFF = "c-off"; // Kolkata, bill reminders switched off
const NZ = "c-nz"; // Pacific/Auckland
const T0 = 1_000;
// Budgets are looked at for people whose transactions changed in the last 6 hours: these changed just before both runs.
const RECENT = Date.parse("2026-12-11T03:00:00Z");
const run = (sql: string, ...v: unknown[]) => DB.prepare(sql).bind(...v).run();
const cat = (u: string, n: number) => `${u}-cat${n}`;

type Row = { user_id: string; kind: string; dedupe_key: string; title: string; body: string; link: string; data: string };
const rows = async (user: string) =>
  (await DB.prepare("select user_id, kind, dedupe_key, title, body, link, data from notifications where user_id = ? order by dedupe_key").bind(user).all<Row>()).results;
const keys = async (user: string) => (await rows(user)).map((r) => r.dedupe_key);
const total = async () => (await DB.prepare("select count(*) n from notifications").first<{ n: number }>())?.n;

async function series(id: string, user: string, nextDue: string, over: { auto?: number; paused?: number; payee?: string | null; category?: number } = {}) {
  await run(
    `insert into recurring_series (id, user_id, type, amount, account_id, category_id, payee, every, unit, start_date, next_index, next_due, auto_post, paused_at, created_at, updated_at)
     values (?, ?, 'expense', 150000, ?, ?, ?, 1, 'month', ?, 0, ?, ?, ?, ?, ?)`,
    id, user, `acc-${user}`, cat(user, over.category ?? 1), over.payee === undefined ? "Rent" : over.payee, nextDue, nextDue, over.auto ?? 0, over.paused ?? null, T0, T0,
  );
}

let tx = 0;
async function txn(user: string, category: number, amount: number, date: string, over: { type?: string; review?: string | null; updatedAt?: number } = {}) {
  await run(
    `insert into transactions (id, user_id, type, amount, account_id, category_id, occurred_at, local_date, review_status, created_at, updated_at)
     values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    `tx-${++tx}`, user, over.type ?? "expense", amount, `acc-${user}`, cat(user, category), T0, date, over.review ?? null, T0, over.updatedAt ?? RECENT,
  );
}

async function budget(id: string, user: string, category: number, month: string, amount: number, over: { rollover?: number; active?: number } = {}) {
  await run(
    "insert into budgets (id, user_id, category_id, month, amount, alert_percent, rollover, active, created_at, updated_at) values (?, ?, ?, ?, ?, 80, ?, ?, ?, ?)",
    id, user, cat(user, category), month, amount, over.rollover ?? 0, over.active ?? 1, T0, T0,
  );
}

async function people(db: D1Database, list: readonly (readonly [string, string, number])[]) {
  const stmts = [];
  for (const [u, zone, weekStart] of list) {
    stmts.push(
      db.prepare("insert into user (id, name, email) values (?, ?, ?)").bind(u, u, `${u}@example.com`),
      db.prepare("insert into user_settings (user_id, timezone, week_starts_on, updated_at) values (?, ?, ?, 1)").bind(u, zone, weekStart),
      db.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Bank', 'bank', 1, 1)").bind(`acc-${u}`, u),
    );
    for (let n = 1; n <= 8; n++) {
      stmts.push(db.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', ?, 1, 1)").bind(cat(u, n), u, ["Bills", "Food", "Rent", "Fun", "Travel", "Misc", "Gym", "Pets"][n - 1]));
    }
  }
  await db.batch(stmts);
}

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  await people(DB, [[IN, "Asia/Kolkata", 5], [LA, "America/Los_Angeles", 4], [OFF, "Asia/Kolkata", 2], [NZ, "Pacific/Auckland", 2]]);
  await run("insert into notification_settings (user_id, bill_due, updated_at) values (?, 0, 1)", OFF);

  // IN: bills due tomorrow and today, ones that must stay quiet, then budgets and a week of spending (Dec 4-10, Dec 1-3 before it).
  await series("s-in-tomorrow", IN, "2026-12-12");
  await series("s-in-today", IN, "2026-12-11", { payee: null, category: 1 });
  await series("s-in-auto", IN, "2026-12-12", { auto: 1 });
  await series("s-in-paused", IN, "2026-12-12", { paused: T0 });
  await series("s-in-later", IN, "2026-12-14");
  await series("s-in-past", IN, "2026-12-10");
  await budget("b-food", IN, 2, "2026-12", 10_000);
  await budget("b-rent", IN, 3, "2026-12", 10_000);
  await budget("b-fun", IN, 4, "2026-12", 10_000);
  await budget("b-travel-nov", IN, 5, "2026-11", 10_000);
  await budget("b-travel", IN, 5, "2026-12", 10_000, { rollover: 1 });
  await budget("b-paused", IN, 7, "2026-12", 10_000, { active: 0 });
  await budget("b-gym-last-month", IN, 8, "2026-11", 10_000);
  await txn(IN, 2, 8_500, "2026-12-05"); // Food 85%: near
  await txn(IN, 3, 12_000, "2026-12-06"); // Rent 120%: over
  await txn(IN, 4, 5_000, "2026-12-07"); // Fun 50%: quiet
  await txn(IN, 5, 2_000, "2026-11-10"); // Travel in November: 8,000 rolls over, so December's limit is 18,000
  await txn(IN, 5, 15_000, "2026-12-08"); // 83% of 18,000: near (it would be over without the rollover)
  await txn(IN, 7, 20_000, "2026-12-09"); // paused budget: quiet
  await txn(IN, 8, 99_999, "2026-11-20"); // last month's budget only: quiet
  await txn(IN, 6, 50_000, "2026-12-02"); // the week before the recap's week
  await txn(IN, 6, 100, "2026-12-10", { type: "income", review: "unreviewed" }); // waiting in Review, but it is 09:30 there: no digest yet

  // LA: bills around its own today (Thu 10 Dec), a quiet week with one purchase, payments waiting in Review.
  await series("s-la-tomorrow", LA, "2026-12-11", { payee: "Gym" });
  await series("s-la-today", LA, "2026-12-10", { payee: "Phone" });
  await series("s-la-later", LA, "2026-12-12");
  await txn(LA, 1, 3_000, "2026-12-04");
  await txn(LA, 1, 100, "2026-12-10", { type: "income", review: "unreviewed" });
  await txn(LA, 1, 100, "2026-12-10", { type: "income", review: "unreviewed" });
  await run(
    "insert into captures (id, user_id, channel, content_hash, received_at, local_date, parser_id, parser_version, confidence, status, created_at, updated_at) values ('cap-la', ?, 'sms', 'h', 1, '2026-12-10', 'p', 6, 0.9, 'pending', 1, 1)",
    LA,
  );

  // OFF: a bill due tomorrow, but the switch is off. NZ: one due tomorrow in its own day.
  await series("s-off", OFF, "2026-12-12");
  await series("s-nz", NZ, "2026-12-12");
  await series("s-nz-later", NZ, "2026-12-13");
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

// 22:00 UTC on Thu 10 Dec: 03:30 Friday in Kolkata (before 09:00), 14:00 Thursday in Los Angeles, 11:00 Friday in Auckland.
const EARLY = new Date("2026-12-10T22:00:00Z");
// 04:00 UTC on Fri 11 Dec: 09:30 Friday in Kolkata, 20:00 Thursday in Los Angeles, 17:00 Friday in Auckland.
const MORNING = new Date("2026-12-11T04:00:00Z");

describe("the notifications run", () => {
  it("before 09:00 local makes budget alerts only: no bills, no recap, no digest", async () => {
    const m = meter(DB);
    const result = await createNotifications(m.DB, EARLY);
    expect(await keys(IN)).toEqual(["budget:b-food:2026-12:near", "budget:b-rent:2026-12:over", "budget:b-travel:2026-12:near"]);
    // Los Angeles (14:00 on its Thursday): its own bills (due today, due tomorrow) and its recap, but no digest before 20:00.
    expect(await keys(LA)).toEqual(["bill:s-la-today:2026-12-10:t0", "bill:s-la-tomorrow:2026-12-11:t-1", "recap:2026-12-03"]);
    expect(await keys(NZ)).toEqual(["bill:s-nz:2026-12-12:t-1"]);
    expect(await keys(OFF)).toEqual([]);
    expect(result.created).toBe(3 + 3 + 1);
    expect(m.queries).toBeLessThanOrEqual(result.queries);
    expect(result.queries).toBeLessThanOrEqual(NOTIFY_QUERY_BUDGET);
  });

  it("writes plain copy with no amounts, the route to open, and the facts in data", async () => {
    const byKey = new Map((await rows(IN)).map((r) => [r.dedupe_key, r]));
    const food = byKey.get("budget:b-food:2026-12:near");
    expect(food).toMatchObject({ kind: "budget_near", title: "Food budget at 85%", body: "20 days left in December.", link: "/plan" });
    expect(JSON.parse(food?.data ?? "{}")).toMatchObject({ budgetId: "b-food", spent: 8_500, limit: 10_000, percent: 85 });
    expect(byKey.get("budget:b-rent:2026-12:over")).toMatchObject({ kind: "budget_over", title: "Rent budget is used up", body: "Tap to see where it went." });
    // The rollover is part of the limit: 10,000 + (10,000 - 2,000) = 18,000, so 15,000 is 83%.
    const travel = byKey.get("budget:b-travel:2026-12:near");
    expect(travel?.title).toBe("Travel budget at 83%");
    expect(JSON.parse(travel?.data ?? "{}")).toMatchObject({ limit: 18_000, spent: 15_000 });
  });

  it("at 09:30 and 20:00 makes what became due in each own day, and skips what an earlier run made", async () => {
    const result = await createNotifications(DB, MORNING);
    expect(await keys(IN)).toEqual([
      "bill:s-in-today:2026-12-11:t0",
      "bill:s-in-tomorrow:2026-12-12:t-1",
      "budget:b-food:2026-12:near",
      "budget:b-rent:2026-12:over",
      "budget:b-travel:2026-12:near",
      "recap:2026-12-04",
    ]);
    const mine = new Map((await rows(IN)).map((r) => [r.dedupe_key, r]));
    expect(mine.get("bill:s-in-tomorrow:2026-12-12:t-1")).toMatchObject({ kind: "bill_due", title: "Rent is due tomorrow", link: "/recurring" });
    expect(mine.get("bill:s-in-today:2026-12-11:t0")?.title).toBe("Bills is due today"); // no payee or note: the category's name
    expect(mine.get("recap:2026-12-04")).toMatchObject({ kind: "weekly_recap", body: "Spending was 21% higher than the week before.", link: "/weekly-review?week=2026-12-04" });
    expect(JSON.parse(mine.get("recap:2026-12-04")?.data ?? "{}")).toEqual({ from: "2026-12-04", to: "2026-12-10", spent: 60_500, previousSpent: 50_000 });
    // 20:00 in Los Angeles: three payments wait (two transactions and one capture); its bills and recap already exist.
    expect(await keys(LA)).toEqual(["bill:s-la-today:2026-12-10:t0", "bill:s-la-tomorrow:2026-12-11:t-1", "recap:2026-12-03", "review:2026-12-10"]);
    expect((await rows(LA)).find((r) => r.kind === "review_digest")).toMatchObject({ title: "3 payments to check", link: "/review" });
    expect(await keys(NZ)).toEqual(["bill:s-nz:2026-12-12:t-1"]);
    expect(await keys(OFF)).toEqual([]);
    expect(result.created).toBe(3 + 1 + 0 + 0);
  });

  it("makes a person's recap only when the week had transactions, and never for a person whose week starts on another day", async () => {
    expect((await keys(NZ)).filter((k) => k.startsWith("recap"))).toEqual([]);
    expect((await keys(OFF)).filter((k) => k.startsWith("recap"))).toEqual([]);
  });

  it("makes nothing more on a repeat, and counts only what it inserted", async () => {
    const before = await total();
    expect((await createNotifications(DB, MORNING)).created).toBe(0);
    expect(await total()).toBe(before);
  });

  it("two overlapping runs make one row", async () => {
    await series("s-in-race", IN, "2026-12-12", { payee: "Race" });
    const [a, b] = await Promise.all([createNotifications(DB, MORNING), createNotifications(DB, MORNING)]);
    expect(a.created + b.created).toBe(1);
    expect((await keys(IN)).filter((k) => k.includes("s-in-race"))).toEqual(["bill:s-in-race:2026-12-12:t-1"]);
  });

  it("does not bring back a notification the person deleted", async () => {
    const row = await DB.prepare("select id from notifications where dedupe_key = 'budget:b-food:2026-12:near'").first<{ id: string }>();
    await removeNotification(DB, IN, row?.id ?? "");
    expect((await createNotifications(DB, MORNING)).created).toBe(0);
    expect((await keys(IN)).filter((k) => k === "budget:b-food:2026-12:near")).toHaveLength(1);
  });

  it("sends one more row when a budget goes from near to over, then no more", async () => {
    await txn(IN, 4, 6_000, "2026-12-11"); // Fun: 5,000 + 6,000 of 10,000 is over (it never made a near row: it was at 50%)
    await txn(IN, 2, 3_000, "2026-12-11"); // Food: 11,500 of 10,000, over (its near row exists)
    expect((await createNotifications(DB, MORNING)).created).toBe(2);
    const k = await keys(IN);
    expect(k).toContain("budget:b-food:2026-12:over");
    expect(k).toContain("budget:b-fun:2026-12:over");
    expect(k).toContain("budget:b-food:2026-12:near");
    expect((await createNotifications(DB, MORNING)).created).toBe(0);
  });

  it("respects the switch for each kind", async () => {
    await run("insert into notification_settings (user_id, budget_over, review_digest, weekly_recap, updated_at) values (?, 0, 0, 0, 1)", IN);
    await txn(IN, 7, 0 + 100_000, "2026-12-11"); // paused budget stays quiet whatever the switches say
    await budget("b-pets", IN, 8, "2026-12", 1_000);
    await txn(IN, 8, 5_000, "2026-12-11"); // over, but budget_over is off
    expect((await createNotifications(DB, MORNING)).created).toBe(0);
    expect((await keys(IN)).some((k) => k.includes("b-pets"))).toBe(false);
  });

  it("a person with no settings row gets the defaults", async () => {
    expect((await keys(LA)).length).toBe(4);
  });

  it("looks at a person's budgets only once their transactions changed in the last 6 hours", async () => {
    await budget("b-nz", NZ, 2, "2026-12", 1_000);
    await txn(NZ, 2, 900, "2026-12-11", { updatedAt: Date.parse("2026-12-10T10:00:00Z") }); // 18 hours before: idle
    expect((await createNotifications(DB, MORNING)).created).toBe(0);
    await txn(NZ, 3, 10, "2026-12-11"); // any change in another category wakes the person up
    expect((await createNotifications(DB, MORNING)).created).toBe(1);
    expect((await rows(NZ)).map((r) => r.title)).toContain("Food budget at 90%");
  });
});
