import type { D1Database, D1PreparedStatement } from "@cloudflare/workers-types";
import { localClock } from "@trace/shared/notifications";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { startD1 } from "../../test/d1-harness";
import { NOTIFY_QUERY_BUDGET, NOTIFY_ZONES_MAX, createNotifications, pickZones } from "./notifications.cron";

// 100 time zones, one person each (ADR 0038): a run serves at most NOTIFY_ZONES_MAX zones per kind, in turns, so every
// zone is served within a few runs; and the digest only looks at zones whose local hour is inside its window.

let DB: D1Database;
let dispose: () => Promise<void>;
const NOW = new Date("2026-12-15T12:00:00Z");
const RECENT = NOW.getTime() - 3_600_000;
const READABLE = Intl.supportedValuesOf("timeZone").filter((z) => { try { return localClock(z, NOW).date.startsWith("2026-12-1"); } catch { return false; } });
// Spread over the whole list (Africa to Pacific), so some zones are in the evening at 12:00 UTC.
const ZONES = Array.from({ length: 100 }, (_, i) => READABLE[Math.floor((i * READABLE.length) / 100)] as string);
const runAt = (i: number) => new Date(NOW.getTime() + i * 1_800_000);

beforeAll(async () => {
  expect(ZONES).toHaveLength(100);
  ({ DB, dispose } = await startD1());
  const stmts: D1PreparedStatement[] = [];
  ZONES.forEach((z, i) => {
    const u = `u${i}`;
    stmts.push(
      DB.prepare("insert into user (id, name, email) values (?, ?, ?)").bind(u, u, `${u}@example.com`),
      DB.prepare("insert into user_settings (user_id, timezone, week_starts_on, updated_at) values (?, ?, 2, 1)").bind(u, z),
      DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Bank', 'bank', 1, 1)").bind(`acc-${u}`, u),
      DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', 'Food', 1, 1)").bind(`${u}-c`, u),
      DB.prepare("insert into budgets (id, user_id, category_id, month, amount, alert_percent, created_at, updated_at) values (?, ?, ?, '2026-12', 10000, 80, 1, 1)").bind(`b-${u}`, u, `${u}-c`),
      DB.prepare(
        "insert into transactions (id, user_id, type, amount, account_id, category_id, occurred_at, local_date, review_status, created_at, updated_at) values (?, ?, 'expense', 8500, ?, ?, 1, '2026-12-14', 'unreviewed', 1, ?)",
      ).bind(`t-${u}`, u, `acc-${u}`, `${u}-c`, RECENT),
    );
  });
  await DB.batch(stmts);
}, 60_000);
afterAll(async () => {
  await dispose?.();
});

describe("pickZones", () => {
  it("returns a short list whole and walks a long one in windows that cover it", () => {
    const list = Array.from({ length: 100 }, (_, i) => i);
    expect(pickZones(list.slice(0, 40), 7)).toEqual(list.slice(0, 40));
    const seen = new Set<number>();
    for (let slot = 1000; slot < 1003; slot++) {
      const part = pickZones(list, slot);
      expect(part).toHaveLength(NOTIFY_ZONES_MAX);
      part.forEach((z) => seen.add(z));
    }
    expect(seen.size).toBe(100);
  });
});

describe("100 zones", () => {
  it("serves every zone within a few runs (budgets, which have no hour window)", async () => {
    const first = await createNotifications(DB, runAt(0));
    expect(first.queries).toBeLessThanOrEqual(NOTIFY_QUERY_BUDGET);
    const count = async () => (await DB.prepare("select count(*) n from notifications where kind = 'budget_near'").first<{ n: number }>())?.n ?? 0;
    expect(await count()).toBe(NOTIFY_ZONES_MAX); // one person a zone: one run serves 40 zones, not all 100
    for (let i = 1; i < 4; i++) await createNotifications(DB, runAt(i));
    expect(await count()).toBe(100);
  });

  it("makes the review digest only for zones whose local hour is 20 or later", async () => {
    const hours = (i: number) => ZONES.map((z) => localClock(z, runAt(i)).hour);
    const eligible = new Set<number>();
    for (let i = 0; i < 4; i++) hours(i).forEach((h, z) => h >= 20 && eligible.add(z));
    expect(eligible.size).toBeGreaterThan(0);
    const made = (await DB.prepare("select user_id from notifications where kind = 'review_digest'").all<{ user_id: string }>()).results.map((r) => Number(r.user_id.slice(1)));
    expect(made.length).toBeGreaterThan(0);
    for (const z of made) expect(eligible.has(z)).toBe(true);
  });
});
