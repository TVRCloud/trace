import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";
import { meter, startD1 } from "../../test/d1-harness";
import { adminDashboard, lastDays } from "./admin-dashboard.service";
import { adminQueue } from "./admin-queue.service";
import { previewAnnouncement, pushedSql } from "./admin-announcement-preview.service";
import { announcementStatus } from "./admin-announcements.service";

// The admin dashboard, push queue, announcement detail and send preview against a real local D1, through the whole app for
// access, privacy, rate limit and "writes nothing", and through the services (with a fixed `now`) for exact numbers.

vi.mock("../../lib/session", async (original) => ({
  ...(await original<typeof import("../../lib/session")>()),
  getSession: async (headers: Headers) => {
    const id = headers.get("x-user");
    if (id) (await import("../../lib/telemetry/request-context")).setRequestUser(id);
    return id ? { user: { id, role: headers.get("x-role") ?? "user" }, session: { id: `s-${id}`, createdAt: new Date() } } : null;
  },
}));

const { default: app } = await import("../../index");

let DB: D1Database;
let dispose: () => Promise<void>;
const ORIGIN = "http://localhost:5173";
const DAY = 86_400_000;
const ctx = { waitUntil: () => {}, passThroughOnException: () => {}, props: {} };
const call = (method: string, path: string, user: string | null, body?: unknown) =>
  app.fetch(
    new Request(`http://localhost/api/admin${path}`, {
      method,
      headers: { "content-type": "application/json", origin: ORIGIN, ...(user ? { "x-user": user, "x-role": user === "adm" ? "admin" : "user" } : {}) },
      body: body === undefined ? undefined : JSON.stringify(body),
    }),
    { DB, BETTER_AUTH_SECRET: "x".repeat(32), BETTER_AUTH_URL: ORIGIN },
    ctx,
  );
const get = async <T>(path: string) => (await (await call("GET", path, "adm")).json()) as T;
const run = (sql: string, ...v: unknown[]) => DB.prepare(sql).bind(...v).run();
const count = async (sql: string) => (await DB.prepare(sql).first<{ n: number }>())?.n;

// 04:00 UTC Fri 11 Dec 2026: 09:30 in Kolkata (awake), 23:00 Thursday in New York (quiet).
const NOW = Date.parse("2026-12-11T04:00:00Z");
const TODAY = Math.floor(NOW / DAY) * DAY;

let seq = 0;
async function person(id: string, over: { tz?: string; created?: number; phone?: boolean; announcement?: 0 | 1; quiet?: [number, number] } = {}) {
  await DB.batch([
    DB.prepare("insert into user (id, name, email, created_at, updated_at) values (?, ?, ?, ?, ?)").bind(id, `Name ${id}`, `${id}@example.com`, over.created ?? NOW - 400 * DAY, NOW),
    DB.prepare("insert into user_settings (user_id, timezone, updated_at) values (?, ?, 1)").bind(id, over.tz ?? "Asia/Kolkata"),
  ]);
  if (over.phone) {
    await DB.batch([
      DB.prepare("insert into session (id, expires_at, token, user_id, created_at, updated_at) values (?, 9999999999999, ?, ?, 1, 1)").bind(`s-${id}`, `t-${id}`, id),
      DB.prepare("insert into push_endpoints (id, user_id, session_id, kind, token, created_at, last_seen_at) values (?, ?, ?, 'fcm', ?, 1, 1)").bind(`e-${id}`, id, `s-${id}`, `tok-${id}`),
    ]);
  }
  if (over.announcement === 0 || over.quiet) {
    await run("insert into notification_settings (user_id, announcement, quiet_start, quiet_end, updated_at) values (?, ?, ?, ?, 1)", id, over.announcement ?? 1, over.quiet?.[0] ?? 1320, over.quiet?.[1] ?? 480);
  }
}

async function note(user: string, over: { kind?: string; title?: string; key?: string; state?: string; note?: string | null; createdAt?: number; deliverAfter?: number; pushedAt?: number | null; readAt?: number | null } = {}) {
  seq += 1;
  await run(
    "insert into notifications (id, user_id, kind, dedupe_key, title, body, link, created_at, deliver_after, push_state, push_note, pushed_at, read_at) values (?, ?, ?, ?, ?, 'body text', '/plan', ?, ?, ?, ?, ?, ?)",
    `n-${seq}`, user, over.kind ?? "budget_near", over.key ?? `k${seq}`, over.title ?? "Food budget at 85%", over.createdAt ?? NOW - 60_000, over.deliverAfter ?? NOW - 60_000,
    over.state ?? "pending", over.note ?? null, over.pushedAt ?? null, over.readAt ?? null,
  );
}

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  await run("insert into user (id, name, email, role, created_at, updated_at) values ('adm', 'Ada Admin', 'adm@example.com', 'admin', ?, ?)", NOW - 500 * DAY, NOW);
}, 60_000);
afterAll(async () => {
  await dispose?.();
});

const auditRows = () => count("select count(*) n from admin_audit");

describe("access", () => {
  it("every new route is 401 signed out and 403 for a plain user, and an admin is let in", async () => {
    vi.spyOn(console, "warn").mockImplementation(() => {});
    await person("plain");
    const routes: [string, string, unknown?][] = [
      ["GET", "/dashboard"],
      ["GET", "/notifications/queue"],
      ["GET", "/announcements/some-id"],
      ["POST", "/announcements/preview", { audience: "all", urgent: false }],
    ];
    for (const [method, path, body] of routes) {
      expect((await call(method, path, null, body)).status, `${method} ${path} signed out`).toBe(401);
      expect((await call(method, path, "plain", body)).status, `${method} ${path} plain user`).toBe(403);
    }
    expect((await call("GET", "/dashboard", "adm")).status).toBe(200);
    expect((await call("GET", "/notifications/queue", "adm")).status).toBe(200);
    expect((await call("POST", "/announcements/preview", "adm", { audience: "all", urgent: false })).status).toBe(200);
    expect((await call("GET", "/announcements/missing", "adm")).status).toBe(404);
  });

  it("the preview needs our origin and JSON", async () => {
    vi.spyOn(console, "warn").mockImplementation(() => {});
    const bad = (headers: Record<string, string>) =>
      app.fetch(new Request("http://localhost/api/admin/announcements/preview", { method: "POST", headers: { "x-user": "adm", "x-role": "admin", ...headers }, body: JSON.stringify({ audience: "all" }) }), { DB, BETTER_AUTH_SECRET: "x".repeat(32), BETTER_AUTH_URL: ORIGIN }, ctx);
    expect((await bad({ "content-type": "application/json", origin: "https://evil.example" })).status).toBe(403);
    expect((await bad({ "content-type": "text/plain", origin: ORIGIN })).status).toBe(403);
  });

  it("the preview body is validated like the send's", async () => {
    for (const body of [{ audience: "users", urgent: false }, { audience: "all", userIds: ["a"] }, { audience: "nobody" }, { audience: "users", userIds: ["a", "a"] }]) {
      const res = await call("POST", "/announcements/preview", "adm", body);
      expect(res.status).toBe(400);
      expect(((await res.json()) as { code: string }).code).toBe("VALIDATION_ERROR");
    }
  });
});

describe("dashboard", () => {
  it("counts people, zero-fills 30 UTC days of sign-ups and 14 of notifications, and reads the other tiles", async () => {
    await DB.batch([DB.prepare("delete from notifications"), DB.prepare("delete from user where id != 'adm'")]);
    await person("d1", { created: TODAY + 3_600_000, phone: true });
    await person("d2", { created: TODAY + 7_200_000 });
    await person("d3", { created: TODAY - 6 * DAY + 5, phone: true }); // inside the last 7 days (oldest day)
    await person("d4", { created: TODAY - 7 * DAY + 5 }); // 8th day back: in the 30, not in the 7
    await person("d5", { created: TODAY - 29 * DAY }); // the first day of the 30
    await person("d6", { created: TODAY - 30 * DAY - 1 }); // one ms too old
    await run("insert into session (id, expires_at, token, user_id, created_at, updated_at) values ('s-dead', 5, 't-dead', 'd2', 1, 1)");
    await run("insert into push_endpoints (id, user_id, session_id, kind, token, created_at, last_seen_at) values ('e-dead', 'd2', 's-dead', 'fcm', 'tok-dead', 1, 1), ('e-d1b', 'd1', 's-d1', 'fcm', 'tok-d1b', 1, 1)");
    await note("d1", { state: "sent", pushedAt: TODAY + 100 });
    await note("d1", { state: "sent", pushedAt: TODAY + 200 });
    await note("d1", { state: "sent", pushedAt: TODAY - 13 * DAY });
    await note("d1", { state: "sent", pushedAt: TODAY - 14 * DAY }); // outside
    await note("d2", { state: "skipped", createdAt: TODAY - DAY + 5 });
    await note("d2", { state: "skipped", createdAt: TODAY - 20 * DAY }); // outside
    await note("d2", { state: "failed", createdAt: TODAY - DAY + 6 }); // failed counts as inbox-only, like the funnel
    await note("d1", { state: "pending" });
    await note("d3", { state: "pending", note: "retry" });
    await run("insert into capture_formats (id, sender, channel, parser_id, parser_version, reason, format, count, first_seen_at, last_seen_at) values ('f1', 'HDFC', 'sms', 'p', 1, 'no_parser', 'x', 3, 1, 2), ('f2', 'SBI', 'sms', 'p', 1, 'no_parser', 'y', 9, 1, 2)");
    await run("insert into app_config (key, value, updated_at, updated_by) values ('auth_look', '\"sheet\"', ?, 'adm'), ('screens', 'true', ?, null)", NOW - 5000, NOW - 9000);

    const dash = await adminDashboard(DB, NOW + 5 * 3_600_000 + 123);
    expect(dash.people.total).toBe(7);
    expect(dash.people.signupsLast30).toHaveLength(30);
    expect(dash.people.signupsLast30.map((d) => d.date)).toEqual(lastDays(NOW, 30).map((d) => new Date(d * DAY).toISOString().slice(0, 10)));
    expect(dash.people.signupsLast30[29]).toEqual({ date: "2026-12-11", count: 2 });
    expect(dash.people.signupsLast30[0]).toEqual({ date: "2026-11-12", count: 1 });
    expect(dash.people.signupsLast30[22]).toEqual({ date: "2026-12-04", count: 1 }); // d4: in the 30, not in the 7
    expect(dash.people.signupsLast30[23]).toEqual({ date: "2026-12-05", count: 1 }); // d3: the oldest of the 7
    expect(dash.people.signupsLast30.reduce((n, d) => n + d.count, 0)).toBe(5); // d6 is a millisecond outside the window
    expect(dash.people.signupsLast30.filter((d) => d.count === 0)).toHaveLength(26); // every other day is a zero, not missing
    expect(dash.people.newLast7).toBe(3);
    expect(dash.push).toEqual({ devices: 3, peopleWithPush: 2 }); // d2's device sits on an expired session; d1 has two live ones
    expect(dash.notifications.sentLast14).toHaveLength(14);
    expect(dash.notifications.sentLast14[0]).toEqual({ date: "2026-11-28", sent: 1, inboxOnly: 0 });
    expect(dash.notifications.sentLast14[12]).toEqual({ date: "2026-12-10", sent: 0, inboxOnly: 2 });
    expect(dash.notifications.sentLast14[13]).toEqual({ date: "2026-12-11", sent: 2, inboxOnly: 0 });
    expect(dash.notifications.sentLast14.reduce((n, d) => n + d.sent + d.inboxOnly, 0)).toBe(5);
    expect(dash.notifications.pending).toBe(2);
    expect(dash.unmatched).toEqual({ shapes: 2, messagesLast14: [] });
    expect(dash.lastConfigChange).toEqual({ at: NOW - 5000, by: { id: "adm", name: "Ada Admin", email: "adm@example.com" } });
  });

  it("a last change whose admin is gone has by null; no change at all is null", async () => {
    await run("update app_config set updated_by = null");
    expect((await adminDashboard(DB, NOW)).lastConfigChange).toEqual({ at: NOW - 5000, by: null });
    await run("delete from app_config");
    expect((await adminDashboard(DB, NOW)).lastConfigChange).toBeNull();
  });

  it("an empty database gives zeroes and full series, not holes", async () => {
    await DB.batch([DB.prepare("delete from notifications"), DB.prepare("delete from user where id != 'adm'"), DB.prepare("delete from capture_formats")]);
    const dash = await adminDashboard(DB, NOW);
    expect(dash.people).toMatchObject({ total: 1, newLast7: 0 });
    expect(dash.people.signupsLast30.every((d) => d.count === 0)).toBe(true);
    expect(dash.notifications.sentLast14.every((d) => d.sent === 0 && d.inboxOnly === 0)).toBe(true);
    expect(dash.push).toEqual({ devices: 0, peopleWithPush: 0 });
  });

  it("over the route: the documented shape, no-store, and nothing written (no activity log row)", async () => {
    const before = await auditRows();
    const res = await call("GET", "/dashboard", "adm");
    expect(res.headers.get("cache-control")).toBe("no-store");
    const json = (await res.json()) as Record<string, Record<string, unknown>>;
    expect(Object.keys(json).sort()).toEqual(["lastConfigChange", "notifications", "people", "push", "unmatched"].sort());
    expect(Object.keys(json.people ?? {}).sort()).toEqual(["newLast7", "signupsLast30", "total"]);
    expect(Object.keys(json.notifications ?? {}).sort()).toEqual(["pending", "sentLast14"]);
    expect(await auditRows()).toBe(before);
  });

  it("reads through indexes: a bounded series and one query for everything", async () => {
    const plan = async (sql: string, ...v: unknown[]) => (await DB.prepare(`explain query plan ${sql}`).bind(...v).all<{ detail: string }>()).results.map((r) => r.detail).join(" | ");
    expect(await plan("select created_at / 86400000 as d, count(*) from \"user\" where created_at >= ?1 group by d", 1)).toContain("user_created_idx");
    expect(await plan("select pushed_at / 86400000 as d, count(*) from notifications where push_state = 'sent' and pushed_at >= ?1 group by d", 1)).toContain("notifications_sent_idx");
    expect(await plan("select created_at / 86400000 as d, count(*) from notifications where push_state in ('skipped', 'failed') and created_at >= ?1 group by d", 1)).toContain("notifications_inbox_only_idx");
    expect(await plan("select max(pushed_at) from notifications where push_state = 'sent'")).toContain("notifications_sent_idx");
    const m = meter(DB);
    await adminDashboard(m.DB, NOW);
    expect(m.queries).toBe(1);
  });
});

describe("push queue", () => {
  const SECRET = "Rent for Priya due";
  it("groups pending rows by kind or announcement, reason and minute, and names automatic alerts by their kind only", async () => {
    await DB.batch([DB.prepare("delete from notifications"), DB.prepare("delete from announcements"), DB.prepare("delete from user where id != 'adm'")]);
    for (const id of ["q1", "q2", "q3"]) await person(id);
    await run("insert into announcements (id, title, body, link, audience, recipients, created_by, created_at) values ('ann1', 'Maintenance tonight', 'b', null, 'all', 2, 'adm', ?)", NOW);
    const later = NOW + 3_600_000;
    await note("q1", { kind: "budget_near", title: SECRET, state: "pending", note: "quiet_hours", deliverAfter: later });
    await note("q2", { kind: "budget_near", title: SECRET, state: "pending", note: "quiet_hours", deliverAfter: later + 20_000 }); // same minute
    await note("q1", { kind: "bill_due", title: SECRET, state: "pending", note: "daily_cap", deliverAfter: NOW + DAY });
    await note("q1", { kind: "announcement", title: "Maintenance tonight", key: "announcement:ann1", state: "pending", note: "retry" });
    await note("q2", { kind: "announcement", title: "Maintenance tonight", key: "announcement:ann1", state: "pending", note: "retry" });
    await note("q3", { kind: "weekly_recap", title: SECRET, state: "pending", deliverAfter: NOW - 1000 });
    await note("q3", { kind: "budget_over", title: SECRET, state: "pending", note: "quiet_hours", deliverAfter: NOW - 1000 }); // its time has passed: due
    await note("q3", { kind: "review_digest", title: SECRET, state: "sent", pushedAt: NOW - 90_000 });
    await note("q2", { kind: "review_digest", title: SECRET, state: "sent", pushedAt: NOW - 30_000 });
    await note("q3", { kind: "bill_due", title: SECRET, state: "skipped", note: "no_device" });
    const q = await adminQueue(DB, NOW);
    expect(q.counts).toEqual({ quietHours: 2, dailyCap: 1, retrying: 2, dueNow: 2 });
    expect(q.lastPushAt).toBe(NOW - 30_000);
    expect(q.nextAt).toBe(later);
    expect(q.groups).toHaveLength(5);
    const by = (label: string, reason: string) => q.groups.find((g) => g.label === label && g.reason === reason);
    expect(by("Budget near the limit", "quiet_hours")).toMatchObject({ kind: "budget_near", announcementId: null, people: 2, deliverAt: later - (later % 60_000) });
    expect(by("Bills due", "daily_cap")).toMatchObject({ people: 1, deliverAt: NOW + DAY });
    expect(by("Maintenance tonight", "retry")).toMatchObject({ kind: "announcement", announcementId: "ann1", people: 2 });
    expect(by("Weekly recap", "due")).toMatchObject({ people: 1 });
    expect(by("Budget over", "due")).toMatchObject({ people: 1 });
    const times = q.groups.map((g) => g.deliverAt);
    expect(times).toEqual(times.toSorted((a, b) => a - b));
    expect(new Set(q.groups.map((g) => g.key)).size).toBe(5);
    // Privacy: nothing of the rows' own titles or bodies, in any field.
    expect(JSON.stringify(q)).not.toContain("Rent");
    expect(JSON.stringify(q)).not.toContain("body text");
  });

  it("lists at most 50 groups, soonest first, while the counts cover the whole queue", async () => {
    await DB.batch([DB.prepare("delete from notifications")]);
    for (let i = 0; i < 60; i++) await note("q1", { kind: "bill_due", state: "pending", note: "quiet_hours", deliverAfter: NOW + 3_600_000 + i * 60_000 });
    const q = await adminQueue(DB, NOW);
    expect(q.groups).toHaveLength(50);
    expect(q.counts.quietHours).toBe(60);
    expect(q.groups[0]?.deliverAt).toBe(NOW + 3_600_000);
    expect(q.groups[49]?.deliverAt).toBe(NOW + 3_600_000 + 49 * 60_000);
  });

  it("an empty queue is zeroes and nulls", async () => {
    await DB.batch([DB.prepare("delete from notifications")]);
    expect(await adminQueue(DB, NOW)).toEqual({ lastPushAt: null, counts: { quietHours: 0, dailyCap: 0, retrying: 0, dueNow: 0 }, nextAt: null, groups: [] });
  });

  it("over the route: the same shape, one D1 call, and nothing written", async () => {
    await note("q1", { kind: "budget_over", state: "pending", note: "retry" });
    const before = await auditRows();
    const json = await get<{ counts: { retrying: number }; groups: { label: string }[] }>("/notifications/queue");
    expect(json.counts.retrying).toBe(1);
    expect(json.groups.map((g) => g.label)).toEqual(["Budget over"]);
    expect(await auditRows()).toBe(before);
    const m = meter(DB);
    await adminQueue(m.DB, NOW);
    expect(m.queries).toBe(1);
  });
});

describe("announcement detail", () => {
  const sendAs = async (body: unknown) => (await (await call("POST", "/announcements", "adm", body)).json()) as { id: string; recipients: number };

  it("shows the announcement, its funnel and each person's phone state, note and times", async () => {
    await DB.batch([DB.prepare("delete from notifications"), DB.prepare("delete from announcements"), DB.prepare("delete from user where id != 'adm'")]);
    for (const id of ["a", "b", "c", "d", "e", "f"]) await person(`r-${id}`);
    const { id, recipients } = await sendAs({ title: "Plan changes", body: "Read the new Plan.", audience: "users", userIds: ["r-a", "r-b", "r-c", "r-d", "r-e", "r-f"], link: "/plan", urgent: true });
    expect(recipients).toBe(6);
    const set = (user: string, sql: string, ...v: unknown[]) => run(`update notifications set ${sql} where user_id = ? and dedupe_key = ?`, ...v, user, `announcement:${id}`);
    await set("r-a", "push_state = 'sent', pushed_at = ?, read_at = ?", NOW, NOW + 5);
    await set("r-b", "push_state = 'pending', push_note = 'quiet_hours', deliver_after = ?", Date.now() + 3_600_000);
    await set("r-f", "push_state = 'pending', push_note = 'daily_cap', deliver_after = ?", Date.now() - 60_000); // its time has passed: due
    await set("r-c", "push_state = 'skipped', push_note = 'no_device'");
    await set("r-d", "push_state = 'failed'");
    await set("r-e", "push_state = 'pending', push_note = 'retry'");
    const before = await auditRows();
    const detail = await get<{ announcement: Record<string, unknown>; funnel: unknown; people: Record<string, unknown>[]; nextCursor: string | null }>(`/announcements/${id}`);
    expect(await auditRows()).toBe(before);
    expect(detail.announcement).toMatchObject({ id, title: "Plan changes", body: "Read the new Plan.", link: "/plan", audience: "users", urgent: true, recipients: 6, createdBy: { id: "adm", name: "Ada Admin", email: "adm@example.com" } });
    expect(detail.announcement.createdAt).toEqual(expect.any(Number));
    expect(detail.funnel).toEqual({ recipients: 6, sentToPhone: 1, waiting: 3, inboxOnly: 2, read: 1 });
    expect(detail.nextCursor).toBeNull();
    const row = (u: string) => detail.people.find((p) => p.userId === u);
    expect(row("r-a")).toEqual({ userId: "r-a", name: "Name r-a", email: "r-a@example.com", phone: "sent", note: null, pushedAt: NOW, readAt: NOW + 5, deliverAt: null });
    expect(row("r-b")).toMatchObject({ phone: "waiting", note: "quiet_hours", pushedAt: null, readAt: null, deliverAt: expect.any(Number) });
    expect(row("r-f")).toMatchObject({ phone: "waiting", note: null, deliverAt: null });
    expect(row("r-c")).toMatchObject({ phone: "inbox_only", note: "no_device", deliverAt: null });
    expect(row("r-d")).toMatchObject({ phone: "inbox_only", note: null });
    expect(row("r-e")).toMatchObject({ phone: "waiting", note: "retry", deliverAt: null });
    expect(detail.people).toHaveLength(6);
  });

  it("pages 50 at a time by keyset with no repeats, and 400 for a bad cursor, 404 for an unknown id", async () => {
    const bulk = Array.from({ length: 112 }, (_, i) => DB.prepare("insert into user (id, name, email) values (?, ?, ?)").bind(`bulk-${i}`, `B ${i}`, `bulk-${i}@example.com`));
    for (let i = 0; i < bulk.length; i += 100) await DB.batch(bulk.slice(i, i + 100));
    const { id, recipients } = await sendAs({ title: "To all", body: "Everyone.", audience: "all" });
    expect(recipients).toBeGreaterThan(112);
    const seen: string[] = [];
    let cursor: string | null = null;
    let pages = 0;
    do {
      const page: { people: { userId: string }[]; nextCursor: string | null } = await get(`/announcements/${id}${cursor ? `?cursor=${cursor}` : ""}`);
      expect(page.people.length).toBeLessThanOrEqual(50);
      if (page.nextCursor) expect(page.people).toHaveLength(50);
      seen.push(...page.people.map((p) => p.userId));
      cursor = page.nextCursor;
      pages++;
    } while (cursor);
    expect(pages).toBe(Math.ceil(recipients / 50));
    expect(new Set(seen).size).toBe(recipients);
    expect((await call("GET", `/announcements/${id}?cursor=abc`, "adm")).status).toBe(400);
    expect(((await (await call("GET", "/announcements/nope", "adm")).json()) as { code: string }).code).toBe("NOT_FOUND");
  });

  it("pages through the dedupe-key index in rowid order, without a sort or a scan", async () => {
    const { results } = await DB.prepare(
      `explain query plan select n.rowid, n.user_id from notifications n join "user" u on u.id = n.user_id
        where n.kind = 'announcement' and n.dedupe_key = ?1 and n.rowid > ?2 order by n.rowid limit 51`,
    ).bind("announcement:x", 0).all<{ detail: string }>();
    const plan = results.map((r) => r.detail).join(" | ");
    expect(plan).toContain("notifications_announcement_idx");
    expect(plan).not.toContain("TEMP B-TREE");
  });
});

describe("announcement list: urgent and status", () => {
  it("derives the status from the counts, and shows urgent", async () => {
    expect(announcementStatus({ sent: 3, waiting: 0 })).toBe("delivered");
    expect(announcementStatus({ sent: 0, waiting: 0 })).toBe("inbox_only");
    expect(announcementStatus({ sent: 0, waiting: 2 })).toBe("waiting");
    expect(announcementStatus({ sent: 1, waiting: 2 })).toBe("partly");
    await DB.batch([DB.prepare("delete from notifications"), DB.prepare("delete from announcements"), DB.prepare("delete from user where id != 'adm'")]);
    for (const id of ["s1", "s2"]) await person(id);
    const ids: Record<string, string> = {};
    for (const [name, urgent] of [["delivered", false], ["waiting", true], ["inbox", false], ["partly", false]] as const) {
      ids[name] = ((await (await call("POST", "/announcements", "adm", { title: name, body: "x", audience: "users", userIds: ["s1", "s2"], urgent })).json()) as { id: string }).id;
    }
    const set = (name: string, user: string, state: string) => run("update notifications set push_state = ?, pushed_at = ? where user_id = ? and dedupe_key = ?", state, state === "sent" ? NOW : null, user, `announcement:${ids[name]}`);
    for (const user of ["s1", "s2"]) {
      await set("delivered", user, "sent");
      await set("waiting", user, "pending");
      await set("inbox", user, "skipped");
    }
    await set("partly", "s1", "sent");
    await set("partly", "s2", "pending");
    const list = await get<{ items: { title: string; urgent: boolean; status: string; recipients: number }[] }>("/announcements");
    const item = (t: string) => list.items.find((i) => i.title === t);
    expect(item("delivered")).toMatchObject({ status: "delivered", urgent: false, recipients: 2 });
    expect(item("waiting")).toMatchObject({ status: "waiting", urgent: true });
    expect(item("inbox")).toMatchObject({ status: "inbox_only", urgent: false });
    expect(item("partly")).toMatchObject({ status: "partly" });
    expect((await DB.prepare("select urgent from announcements where id = ?").bind(ids.waiting).first<{ urgent: number }>())?.urgent).toBe(1);
  });

  it("announcements made before migration 0021 read as not urgent", async () => {
    await run("insert into announcements (id, title, body, link, audience, recipients, created_by, created_at) values ('old', 'Old one', 'b', null, 'all', 0, null, 1)");
    const list = await get<{ items: { id: string; urgent: boolean; status: string; createdBy: unknown }[] }>("/announcements");
    expect(list.items.find((i) => i.id === "old")).toMatchObject({ urgent: false, status: "inbox_only", createdBy: null });
  });
});

describe("send preview", () => {
  const preview = (body: Parameters<typeof previewAnnouncement>[1], now = NOW) => previewAnnouncement(DB, body, now);
  it("counts recipients, phones, quiet hours (in each person's zone) and the daily cap, with the send's rules", async () => {
    await DB.batch([DB.prepare("delete from notifications"), DB.prepare("delete from user where id != 'adm'")]);
    await person("v1", { phone: true }); // Kolkata 09:30: awake
    await person("v2", { phone: true, tz: "America/New_York" }); // 23:00: quiet
    await person("v3"); // no phone
    await person("v4", { phone: true, announcement: 0 }); // switched off
    await person("v5", { phone: true }); // already had four today
    await person("v6", { phone: true, tz: "America/New_York" }); // four, but before its local day began
    await person("v7", { phone: true, quiet: [0, 0] }); // start equals end: no quiet hours
    for (let i = 0; i < 4; i++) {
      await note("v5", { state: "sent", pushedAt: NOW - 120_000 - i });
      await note("v6", { state: "sent", pushedAt: NOW - 30 * 3_600_000 - i });
    }
    await note("v4", { state: "sent", pushedAt: NOW - 1000 });
    expect(await preview({ audience: "all", urgent: false })).toEqual({ recipients: 7, withPhone: 5, inboxOnly: 2, inQuietHours: 2, overCap: 1, instant: 2, summaryOnly: 1 });
    // Urgent ignores quiet hours; the cap still applies.
    expect(await preview({ audience: "all", urgent: true })).toEqual({ recipients: 7, withPhone: 5, inboxOnly: 2, inQuietHours: 0, overCap: 1, instant: 4, summaryOnly: 1 });
    // Chosen people: ids that do not exist and people who switched it off are left out, like the send.
    expect(await preview({ audience: "users", urgent: false, userIds: ["v1", "v2", "v4", "ghost"] })).toEqual({ recipients: 2, withPhone: 2, inboxOnly: 0, inQuietHours: 1, overCap: 0, instant: 1, summaryOnly: 0 });
    expect(await preview({ audience: "users", urgent: false, userIds: ["v5", "v3"] })).toEqual({ recipients: 2, withPhone: 1, inboxOnly: 1, inQuietHours: 0, overCap: 1, instant: 0, summaryOnly: 1 });
    // 12 hours later (16:00 UTC) New York is awake (11:00).
    expect((await preview({ audience: "all", urgent: false }, NOW + 12 * 3_600_000)).inQuietHours).toBe(0);
    // A person whose phone session expired no longer counts as having one.
    await run("update session set expires_at = 5 where id = 's-v1'");
    expect((await preview({ audience: "all", urgent: false })).withPhone).toBe(4);
  });

  it("summaryOnly: over-cap people whose summary has not gone today; the others wait. An over-cap person in quiet hours is held first", async () => {
    await DB.batch([DB.prepare("delete from notifications"), DB.prepare("delete from user where id != 'adm'")]);
    await person("c1", { phone: true }); // over the cap, no summary yet today
    await person("c2", { phone: true }); // over the cap, summary already went today
    await person("c3", { phone: true, tz: "America/New_York" }); // over the cap, but in quiet hours
    for (const u of ["c1", "c2", "c3"]) for (let i = 0; i < 4; i++) await note(u, { state: "sent", pushedAt: NOW - 120_000 - i });
    await run("update push_endpoints set summary_at = ? where user_id = 'c2'", NOW - 60_000);
    expect(await preview({ audience: "all", urgent: false })).toEqual({ recipients: 4, withPhone: 3, inboxOnly: 1, inQuietHours: 1, overCap: 3, instant: 0, summaryOnly: 1 });
    // Urgent: c3 is no longer held by quiet hours, so it gets the summary too.
    expect(await preview({ audience: "all", urgent: true })).toEqual({ recipients: 4, withPhone: 3, inboxOnly: 1, inQuietHours: 0, overCap: 3, instant: 0, summaryOnly: 2 });
  });

  it("reads the sent-today rows through notifications_sent_idx, not the per-user index", async () => {
    for (const only of [false, true]) {
      const { results } = await DB.prepare(`explain query plan ${pushedSql(only)}`).bind(NOW, JSON.stringify(["c1"]), NOW - 1).all<{ detail: string }>();
      const plan = results.map((r) => r.detail).join(" | ");
      // Everyone: the last 36 hours of pushes drive it. Chosen people (at most 500): each person's own rows by the per-user index.
      expect(plan).toContain(only ? "notifications_user_created_idx" : "notifications_sent_idx");
      expect(plan).not.toContain("notifications_user_dedupe_uq");
    }
  });

  it("is one D1 call per preview, whatever the audience", async () => {
    const m = meter(DB);
    await previewAnnouncement(m.DB, { audience: "all", urgent: false }, NOW);
    await previewAnnouncement(m.DB, { audience: "users", urgent: false, userIds: ["v1"] }, NOW);
    expect(m.queries).toBe(2);
  });

  it("over the route: the documented shape, no activity log row, and 300 an hour per admin then 429", async () => {
    vi.spyOn(console, "warn").mockImplementation(() => {});
    await run("delete from rate_limit where key like 'api:adminPreview:%'");
    const before = await auditRows();
    const first = await call("POST", "/announcements/preview", "adm", { audience: "all", urgent: false });
    expect(Object.keys((await first.json()) as object).sort()).toEqual(["inQuietHours", "inboxOnly", "instant", "overCap", "recipients", "summaryOnly", "withPhone"]);
    for (let i = 1; i < 300; i++) expect((await call("POST", "/announcements/preview", "adm", { audience: "all", urgent: false })).status).toBe(200);
    const limited = await call("POST", "/announcements/preview", "adm", { audience: "all", urgent: false });
    expect(limited.status).toBe(429);
    expect(limited.headers.get("retry-after")).toBeTruthy();
    expect(((await limited.json()) as { code: string }).code).toBe("RATE_LIMITED");
    expect(await auditRows()).toBe(before);
  }, 60_000);
});
