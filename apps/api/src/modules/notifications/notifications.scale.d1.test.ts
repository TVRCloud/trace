import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { meter, startD1 } from "../../test/d1-harness";
import { NOTIFY_QUERY_BUDGET, createNotifications } from "./notifications.cron";

// What a run costs with a realistic crowd (ADR 0038 research, section 6): 50 people in four time zones, each with 10
// budgets, 5 bills, 30 transactions and a payment waiting. Counts D1's own rows read and queries, and checks the query
// plans for scans of the big tables.

let DB: D1Database;
let dispose: () => Promise<void>;
const ZONES = ["Asia/Kolkata", "Asia/Kolkata", "Asia/Kolkata", "America/Los_Angeles", "Europe/London", "Australia/Sydney"];
const USERS = 50;
// One person in ten spent in the last hours; the others are idle.
const ACTIVE_AT = Date.parse("2026-12-10T14:00:00Z");
// 14:45 UTC on Thu 10 Dec: 20:15 in Kolkata (digest hour), 14:45 in London, 06:45 in Los Angeles, 01:45 Friday in Sydney.
const NOW = new Date("2026-12-10T14:45:00Z");

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  // Seeded with SQL (a recursive counter), a handful of statements instead of thousands of round trips.
  const people = `with recursive n(i) as (select 0 union all select i + 1 from n where i < ${USERS - 1})`;
  const things = `${people}, c(k) as (select 0 union all select k + 1 from c where k < 9)`;
  const zone = `case i % ${ZONES.length} ${ZONES.map((z, i) => `when ${i} then '${z}'`).join(" ")} end`;
  await DB.batch([
    DB.prepare(`${people} insert into user (id, name, email) select 'u' || i, 'u' || i, 'u' || i || '@example.com' from n`),
    DB.prepare(`${people} insert into user_settings (user_id, timezone, week_starts_on, updated_at) select 'u' || i, ${zone}, 4, 1 from n`),
    DB.prepare(`${people} insert into accounts (id, user_id, name, type, created_at, updated_at) select 'a-u' || i, 'u' || i, 'Bank', 'bank', 1, 1 from n`),
    DB.prepare(`${people} insert into captures (id, user_id, channel, content_hash, received_at, local_date, parser_id, parser_version, confidence, status, created_at, updated_at) select 'cap-u' || i, 'u' || i, 'sms', 'h', 1, '2026-12-10', 'p', 6, 0.9, 'pending', 1, 1 from n`),
    DB.prepare(`${things} insert into categories (id, user_id, kind, name, created_at, updated_at) select 'c' || k || '-u' || i, 'u' || i, 'expense', 'Cat ' || k, 1, 1 from n, c`),
    DB.prepare(`${things} insert into budgets (id, user_id, category_id, month, amount, rollover, created_at, updated_at) select 'b' || k || '-u' || i, 'u' || i, 'c' || k || '-u' || i, '2026-12', 10000, k % 2, 1, 1 from n, c`),
    // Three of the ten are near their limit, one is over; the last is waiting in Review. One person in ten spent in the last hours.
    DB.prepare(
      `${things} insert into transactions (id, user_id, type, amount, account_id, category_id, occurred_at, local_date, review_status, created_at, updated_at)
       select 't' || k || '-u' || i, 'u' || i, 'expense', case when k < 3 then 8500 when k = 3 then 12000 else 500 end, 'a-u' || i, 'c' || k || '-u' || i, 1, '2026-12-05',
              case when k = 9 then 'unreviewed' end, 1, case when i % 10 = 0 then ${ACTIVE_AT} else 1 end from n, c`,
    ),
    DB.prepare(
      `${things} insert into recurring_series (id, user_id, type, amount, account_id, category_id, payee, every, unit, start_date, next_index, next_due, auto_post, created_at, updated_at)
       select 's' || k || '-u' || i, 'u' || i, 'expense', 1000, 'a-u' || i, 'c0-u' || i, 'Bill', 1, 'month', '2026-12-01', 0, case when k < 2 then '2026-12-11' else '2027-01-05' end, 0, 1, 1 from n, c where k < 5`,
    ),
    DB.prepare(
      `${people}, d(k) as (select 0 union all select k + 1 from d where k < 19)
       insert into transactions (id, user_id, type, amount, account_id, category_id, occurred_at, local_date, created_at, updated_at)
       select 'x' || k || '-u' || i, 'u' || i, 'expense', 100, 'a-u' || i, 'c5-u' || i, 1, '2026-11-' || printf('%02d', k + 1), 1, 1 from n, d`,
    ),
  ]);
}, 120_000);

afterAll(async () => {
  await dispose?.();
});

describe("a run with a crowd", () => {
  it("stays within the query budget, catches up over a few runs, and then reads little", async () => {
    const m = meter(DB);
    const cpu0 = process.cpuUsage();
    const first = await createNotifications(m.DB, NOW);
    const cpu = process.cpuUsage(cpu0);
    const firstStats = { queries: m.queries, rowsRead: m.rowsRead, rowsWritten: m.rowsWritten };
    expect(first.queries).toBeLessThanOrEqual(NOTIFY_QUERY_BUDGET);
    expect(firstStats.queries).toBe(first.queries);
    expect(first.created).toBeGreaterThan(0);

    // Each kind is capped per run, so a crowd's alerts land over a few runs (30 minutes apart).
    let runs = 1;
    let created = first.created;
    for (;;) {
      m.reset();
      const next = await createNotifications(m.DB, NOW);
      expect(next.queries).toBeLessThanOrEqual(NOTIFY_QUERY_BUDGET);
      if (!next.created) break;
      created += next.created;
      runs++;
    }
    const steady = { queries: m.queries, rowsRead: m.rowsRead };
    console.log("scale", JSON.stringify({ people: USERS, firstRun: { ...first, ...firstStats, cpuMs: (cpu.user + cpu.system) / 1000 }, runsToCatchUp: runs, created, steady }));
    expect(steady.queries).toBe(6); // zones, four reads that find nothing new, one prune window
    expect(steady.rowsRead).toBeLessThan(USERS * 40);
  });

  it("reads every table through an index (EXPLAIN QUERY PLAN), never a scan of a big table", async () => {
    // Record each statement the run prepares with its bound values, then ask SQLite for its plan.
    const seen: { sql: string; binds: unknown[] }[] = [];
    const recording = new Proxy(DB, {
      get(target, key) {
        if (key !== "prepare") {
          const v = Reflect.get(target, key) as unknown;
          return typeof v === "function" ? (v as (...a: unknown[]) => unknown).bind(target) : v;
        }
        return (sql: string) => {
          const stmt = target.prepare(sql);
          return new Proxy(stmt, {
            get(t, k) {
              if (k === "bind") return (...binds: unknown[]) => (seen.push({ sql, binds }), t.bind(...binds));
              const v = Reflect.get(t, k) as unknown;
              return typeof v === "function" ? (v as (...a: unknown[]) => unknown).bind(t) : v;
            },
          });
        };
      },
    });
    await createNotifications(recording, NOW);
    const reads = seen.filter((q) => /^\s*(with|select)\b/i.test(q.sql) && !/\bdelete from\b/i.test(q.sql));
    expect(reads.length).toBeGreaterThanOrEqual(4);
    const BIG = /\b(SCAN|SEARCH)\b.*?\b(recurring_series|budgets|transactions|captures|notifications|category_month_totals|categories|accounts)\b(?! USING)/;
    for (const q of reads) {
      const plan = (await DB.prepare(`explain query plan ${q.sql}`).bind(...q.binds).all<{ detail: string }>()).results.map((r) => r.detail);
      for (const line of plan) expect(line, q.sql.slice(0, 60)).not.toMatch(BIG);
      console.log("PLAN", q.sql.replace(/\s+/g, " ").slice(0, 50), JSON.stringify(plan));
    }
  });
});
