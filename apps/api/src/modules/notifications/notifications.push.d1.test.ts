import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { pushUserMark } from "@trace/shared/push-user-mark";
import { forgetAccessToken } from "../../lib/push/fcm";
import { meter, startD1 } from "../../test/d1-harness";
import { type FakeGoogle, fakeGoogle, testPrivateKey } from "../../test/push-key";
import { createNotifications, ENDPOINT_KEEP_DAYS, NOTIFY_WORST_QUERIES } from "./notifications.cron";
import { PUSH_CRON, SEND_MAX, SEND_OVERHEAD, SUBREQUEST_LIMIT, sendNotifications } from "./notifications.push";

// The cron's send step against a real local D1 and a fake Google: quiet hours, the daily cap and its one summary, rows
// that expire, devices that die or fail, a missing key, and how many subrequests a whole run uses.

let DB: D1Database;
let dispose: () => Promise<void>;
let env: { FCM_PROJECT_ID: string; FCM_CLIENT_EMAIL: string; FCM_PRIVATE_KEY: string };
let google: FakeGoogle;
// 04:00 UTC Fri 11 Dec: 09:30 in Kolkata, 23:00 Thursday in New York (quiet there).
const NOW = Date.parse("2026-12-11T04:00:00Z");
const run = (sql: string, ...v: unknown[]) => DB.prepare(sql).bind(...v).run();

type Row = { id: string; push_state: string; pushed_at: number | null; deliver_after: number | null };
const rowsOf = async (user: string) => (await DB.prepare("select id, push_state, pushed_at, deliver_after from notifications where user_id = ? order by id").bind(user).all<Row>()).results;
const states = async (user: string) => (await rowsOf(user)).map((r) => r.push_state);
const endpoints = async (user: string) => (await DB.prepare("select id, fail_count, summary_at from push_endpoints where user_id = ? order by id").bind(user).all<{ id: string; fail_count: number; summary_at: number | null }>()).results;

async function person(user: string, tz: string, tokens: string[], settings: { quietStart?: number; quietEnd?: number } = {}) {
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, ?, ?)").bind(user, user, `${user}@example.com`),
    DB.prepare("insert into user_settings (user_id, timezone, updated_at) values (?, ?, 1)").bind(user, tz),
    DB.prepare("insert into session (id, expires_at, token, user_id, created_at, updated_at) values (?, 9999999999999, ?, ?, 1, 1)").bind(`s-${user}`, `st-${user}`, user),
    ...tokens.map((t, i) =>
      DB.prepare("insert into push_endpoints (id, user_id, session_id, kind, token, created_at, last_seen_at) values (?, ?, ?, 'fcm', ?, ?, ?)").bind(`${user}-e${i + 1}`, user, `s-${user}`, t, NOW, NOW),
    ),
  ]);
  if (settings.quietStart !== undefined) await run("insert into notification_settings (user_id, quiet_start, quiet_end, updated_at) values (?, ?, ?, 1)", user, settings.quietStart, settings.quietEnd ?? 480);
}

let k = 0;
async function note(user: string, over: { kind?: string; data?: string | null; createdAt?: number; deliverAfter?: number; state?: string } = {}) {
  k += 1;
  await run(
    "insert into notifications (id, user_id, kind, dedupe_key, title, body, link, data, created_at, deliver_after, push_state) values (?, ?, ?, ?, 'Food budget at 85%', '20 days left in December.', '/plan', ?, ?, ?, ?)",
    `n-${String(k).padStart(4, "0")}`, user, over.kind ?? "budget_near", `k${k}`, over.data ?? null, over.createdAt ?? NOW - 60_000, over.deliverAfter ?? NOW - 60_000, over.state ?? "pending",
  );
}

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  env = { FCM_PROJECT_ID: "proj", FCM_CLIENT_EMAIL: "svc@proj.iam.gserviceaccount.com", FCM_PRIVATE_KEY: await testPrivateKey() };
}, 60_000);
afterAll(async () => {
  await dispose?.();
});
beforeEach(async () => {
  google = fakeGoogle();
  forgetAccessToken();
  // Each test starts with an empty queue, so a count of rows or sends is about its own people only.
  await DB.batch([DB.prepare("delete from notifications"), DB.prepare("delete from push_endpoints"), DB.prepare("delete from push_state")]);
});

describe("the send step", () => {
  it("pushes a due row as a data-only message and marks it sent", async () => {
    await person("p-basic", "Asia/Kolkata", ["tok-basic"]);
    await note("p-basic");
    const result = await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(result).toMatchObject({ configured: true, rows: 1, sent: 1, skipped: 0, fetches: 2 });
    expect(google.sent).toHaveLength(1);
    expect(google.sent[0]).toMatchObject({
      token: "tok-basic",
      data: { id: "n-0001", kind: "budget_near", title: "Food budget at 85%", body: "20 days left in December.", link: "/plan", u: await pushUserMark("p-basic") },
      android: { priority: "HIGH", ttl: "21600s" },
    });
    expect(google.sent[0]).not.toHaveProperty("notification");
    expect(google.sent[0]?.android).not.toHaveProperty("collapse_key");
    expect(await rowsOf("p-basic")).toEqual([{ id: "n-0001", push_state: "sent", pushed_at: NOW, deliver_after: NOW - 60_000 }]);
    // Nothing the log or a response could carry holds the token or the access token except the request to Google itself.
    expect(JSON.stringify(result)).not.toContain("tok-basic");
  });

  it("does not push the same row twice, nor a row still in the future", async () => {
    await person("p-once", "Asia/Kolkata", ["tok-once"]);
    await note("p-once");
    await note("p-once", { deliverAfter: NOW + 3_600_000 });
    await sendNotifications(DB, env, 0, NOW, google.fetch);
    const again = await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(again.rows).toBe(0);
    expect(google.sent.filter((m) => m.token === "tok-once")).toHaveLength(1);
    expect(await states("p-once")).toEqual(["sent", "pending"]);
  });

  it("leaves rows made before push (skipped) alone", async () => {
    await person("p-old", "Asia/Kolkata", ["tok-old"]);
    await note("p-old", { state: "skipped" });
    expect((await sendNotifications(DB, env, 0, NOW, google.fetch)).rows).toBe(0);
  });

  it("delays a row in quiet hours to the end of them, then sends it", async () => {
    await person("p-quiet", "America/New_York", ["tok-quiet"]);
    await note("p-quiet");
    const first = await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(first).toMatchObject({ delayed: 1, sent: 0, fetches: 0 });
    const [row] = await rowsOf("p-quiet");
    expect(row).toMatchObject({ push_state: "pending", deliver_after: NOW + 9 * 3_600_000 });
    // Before the end: not even read. At 08:00 in New York: sent.
    expect((await sendNotifications(DB, env, 0, NOW + 8 * 3_600_000, google.fetch)).rows).toBe(0);
    const later = await sendNotifications(DB, env, 0, NOW + 9 * 3_600_000, google.fetch);
    expect(later.sent).toBe(1);
    expect(await states("p-quiet")).toEqual(["sent"]);
  });

  it("respects the person's own quiet hours, and none when start equals end", async () => {
    await person("p-night-owl", "Asia/Kolkata", ["tok-owl"], { quietStart: 0, quietEnd: 0 });
    await note("p-night-owl", { createdAt: NOW - 60_000 });
    await person("p-morning-quiet", "Asia/Kolkata", ["tok-mq"], { quietStart: 9 * 60, quietEnd: 10 * 60 });
    await note("p-morning-quiet");
    const r = await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(r).toMatchObject({ sent: 1, delayed: 1 });
    expect((await rowsOf("p-morning-quiet"))[0]?.deliver_after).toBe(NOW + 30 * 60_000);
  });

  it("sends four a local day, sends one summary that covers the rest (then they are skipped), once a day", async () => {
    await person("p-cap", "Asia/Kolkata", ["tok-cap1", "tok-cap2"]);
    for (let i = 0; i < 6; i++) await note("p-cap");
    const first = await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(first).toMatchObject({ sent: 4, skipped: 2 });
    expect(await states("p-cap")).toEqual(["sent", "sent", "sent", "sent", "skipped", "skipped"]);
    const summaries = google.sent.filter((m) => m.data.kind === "summary");
    expect(summaries).toHaveLength(2); // one per device
    expect(summaries[0]?.data).toEqual({ id: "summary", kind: "summary", title: "2 new in Trace", body: "Tap to see them.", link: "/notifications", u: await pushUserMark("p-cap") });
    expect(google.sent).toHaveLength(4 * 2 + 2);
    expect((await endpoints("p-cap")).every((e) => e.summary_at === NOW)).toBe(true);
    // Later the same day: no second summary, and the rows past the cap wait (pending) for the next day.
    for (let i = 0; i < 2; i++) await note("p-cap");
    const before = google.sent.length;
    await sendNotifications(DB, env, 0, NOW + 3_600_000, google.fetch);
    expect(google.sent).toHaveLength(before);
    expect((await states("p-cap")).slice(6)).toEqual(["pending", "pending"]);
  });

  it("holds rows past the cap to the next local day, so ten of them do not block another person's row", async () => {
    await person("p-over", "Asia/Kolkata", ["tok-over"]);
    await run("update push_endpoints set summary_at = ? where user_id = 'p-over'", NOW - 60_000); // today's summary already went
    for (let i = 0; i < 14; i++) await note("p-over");
    await run("update notifications set push_state = 'sent', pushed_at = ? where id in (select id from notifications where user_id = 'p-over' order by id limit 4)", NOW - 120_000);
    await person("p-other", "Asia/Kolkata", ["tok-other"]);
    await note("p-other", { deliverAfter: NOW - 30_000 }); // behind all ten in the queue's order
    const first = await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(first.delayed).toBe(10);
    expect(google.sent).toHaveLength(1); // p-other's
    const held = (await rowsOf("p-over")).filter((r) => r.push_state === "pending");
    expect(held).toHaveLength(10);
    // Next local day 00:00 in Kolkata is 18:30 UTC; quiet hours (22:00-08:00) run through midnight, so 08:00 local.
    expect(held.every((r) => r.deliver_after === Date.parse("2026-12-11T18:30:00Z") + 8 * 3_600_000)).toBe(true);
    // The next run reads none of them.
    expect((await sendNotifications(DB, env, 0, NOW + 1_800_000, google.fetch)).rows).toBe(0);
  });

  it("starts the cap again the next local day", async () => {
    await person("p-day", "Asia/Kolkata", ["tok-day"]);
    for (let i = 0; i < 5; i++) await note("p-day");
    await sendNotifications(DB, env, 0, NOW, google.fetch);
    const nextDay = NOW + 24 * 3_600_000;
    for (let i = 0; i < 5; i++) await note("p-day", { createdAt: nextDay - 60_000, deliverAfter: nextDay - 60_000 });
    google.sent.length = 0;
    await sendNotifications(DB, env, 0, nextDay, google.fetch);
    expect(google.sent.filter((m) => m.data.kind === "budget_near")).toHaveLength(4);
    expect(google.sent.filter((m) => m.data.kind === "summary")).toHaveLength(1);
  });

  it("skips what is stale or no longer useful: older than two days, a bill whose day passed, a person with no device", async () => {
    await person("p-stale", "Asia/Kolkata", ["tok-stale"]);
    await note("p-stale", { createdAt: NOW - 3 * 86_400_000 });
    await note("p-stale", { kind: "bill_due", data: JSON.stringify({ dueDate: "2026-12-10" }) });
    await person("p-nodevice", "Asia/Kolkata", []);
    await note("p-nodevice");
    const r = await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(r).toMatchObject({ skipped: 3, sent: 0, fetches: 0 });
    expect(await states("p-stale")).toEqual(["skipped", "skipped"]);
    expect(await states("p-nodevice")).toEqual(["skipped"]);
    expect(google.tokenCalls).toBe(0);
  });

  it("deletes a device Google says is gone, and skips the row", async () => {
    await person("p-dead", "Asia/Kolkata", ["dead-1"]);
    await note("p-dead");
    const r = await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(r).toMatchObject({ deadEndpoints: 1, sent: 0 });
    expect(await endpoints("p-dead")).toEqual([]);
    expect(await states("p-dead")).toEqual(["skipped"]);
  });

  it("deletes a device whose token Google calls invalid (400), but only that one", async () => {
    await person("p-bad", "Asia/Kolkata", ["bad-1", "good-1"]);
    await note("p-bad");
    await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect((await endpoints("p-bad")).map((e) => e.id)).toEqual(["p-bad-e2"]);
    expect(await states("p-bad")).toEqual(["sent"]);
  });

  it("never charges a device for an outage, a 403 that is not a sender mismatch, or a 429: the row stays pending", async () => {
    for (const kind of ["busy", "down", "forbidden"]) {
      await person(`p-${kind}`, "Asia/Kolkata", [`${kind}-1`]);
      await note(`p-${kind}`);
    }
    for (let i = 0; i < 3; i++) await sendNotifications(DB, env, 0, NOW, google.fetch);
    for (const kind of ["busy", "down", "forbidden"]) {
      expect(await states(`p-${kind}`)).toEqual(["pending"]);
      expect(await endpoints(`p-${kind}`)).toMatchObject([{ fail_count: 0 }]);
    }
  });

  it("deletes a device whose token belongs to another Firebase project (403 sender id mismatch)", async () => {
    await person("p-mismatch", "Asia/Kolkata", ["mismatch-1"]);
    await note("p-mismatch");
    await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(await endpoints("p-mismatch")).toEqual([]);
  });

  it("stops sending for the rest of the run after a 429", async () => {
    await person("p-a-busy", "Asia/Kolkata", ["busy-a"]);
    await note("p-a-busy");
    await person("p-b-fine", "Asia/Kolkata", ["tok-b"]);
    await note("p-b-fine");
    await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(google.sent.map((m) => m.token)).toEqual(["busy-a"]);
    expect(await states("p-b-fine")).toEqual(["pending"]);
  });

  it("does not push to a device whose session has expired or was removed, and skips the row", async () => {
    await person("p-expired", "Asia/Kolkata", ["tok-expired"]);
    await run("update session set expires_at = ? where user_id = 'p-expired'", NOW - 1);
    await note("p-expired");
    await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(google.sent).toHaveLength(0);
    expect(await states("p-expired")).toEqual(["skipped"]);
  });

  it("skips a row the person already read or deleted", async () => {
    await person("p-read", "Asia/Kolkata", ["tok-read"]);
    await note("p-read");
    await note("p-read");
    await run("update notifications set read_at = 5 where id = 'n-' || substr('0000' || (select min(rowid) from notifications), -4)");
    await run("update notifications set deleted_at = 5 where user_id = 'p-read' and read_at is null");
    await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(google.sent).toHaveLength(0);
    expect(await states("p-read")).toEqual(["skipped", "skipped"]);
  });

  it("on a 401 from FCM forgets the cached access token, keeps the row pending, and charges no device", async () => {
    await person("p-401", "Asia/Kolkata", ["tok-401"]);
    await note("p-401");
    const calls: string[] = [];
    const refused = (async (url: string | URL | Request, init?: RequestInit) => {
      calls.push(String(url));
      return String(url).includes("oauth2") ? google.fetch(url, init) : new Response("{}", { status: 401 });
    }) as typeof fetch;
    await sendNotifications(DB, env, 0, NOW, refused);
    expect(await states("p-401")).toEqual(["pending"]);
    expect((await endpoints("p-401"))[0]?.fail_count).toBe(0);
    expect((await DB.prepare("select count(*) n from push_state").first<{ n: number }>())?.n).toBe(0);
    // Next run: a fresh token is fetched (memory was cleared too), and the send works.
    const again = await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(again.sent).toBe(1);
    expect(google.tokenCalls).toBe(2);
  });

  it("is off without the FCM secrets: nothing is sent, fresh rows wait, rows past two days are skipped", async () => {
    await person("p-nokey", "Asia/Kolkata", ["tok-nokey"]);
    await note("p-nokey");
    await note("p-nokey", { createdAt: NOW - 3 * 86_400_000 });
    const r = await sendNotifications(DB, {}, 0, NOW, google.fetch);
    expect(r).toMatchObject({ configured: false, skipped: 1, queries: 1, fetches: 0 });
    expect(await states("p-nokey")).toEqual(["pending", "skipped"]);
    expect(google.sent).toHaveLength(0);
    // Once the secrets exist, the waiting row goes out.
    await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(await states("p-nokey")).toEqual(["sent", "skipped"]);
  });

  it("a failed token exchange leaves rows pending and charges no device", async () => {
    await person("p-auth", "Asia/Kolkata", ["tok-auth"]);
    await note("p-auth");
    const refuse = (async () => new Response("{}", { status: 401 })) as unknown as typeof fetch;
    await sendNotifications(DB, env, 0, NOW, refuse);
    expect(await states("p-auth")).toEqual(["pending"]);
    expect((await endpoints("p-auth"))[0]?.fail_count).toBe(0);
  });
});

describe("the queue stays drained", () => {
  it("sweeps pending rows of people with no live device, so they never use the read slots", async () => {
    await person("p-gone", "Asia/Kolkata", []);
    for (let i = 0; i < 30; i++) await note("p-gone", { deliverAfter: NOW - 3_600_000 });
    await person("p-live", "Asia/Kolkata", ["tok-live"]);
    await note("p-live");
    const r = await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(google.sent.map((m) => m.token)).toEqual(["tok-live"]);
    expect(r.sent).toBe(1);
    expect((await states("p-gone")).every((s) => s === "skipped")).toBe(true);
    expect(r.skipped).toBe(30);
  });

  it("sweeps on its own when nothing else is due", async () => {
    await person("p-gone2", "Asia/Kolkata", []);
    await note("p-gone2");
    const r = await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(r).toMatchObject({ rows: 0, skipped: 1, queries: 2 });
    expect(await states("p-gone2")).toEqual(["skipped"]);
  });

  it("sends an announcement after the person's other kinds, even when it was made first", async () => {
    await person("p-order", "Asia/Kolkata", ["tok-order"]);
    await note("p-order", { kind: "announcement", deliverAfter: NOW - 3_600_000 });
    await note("p-order", { kind: "budget_near", deliverAfter: NOW - 60_000 });
    await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(google.sent.map((m) => m.data.kind)).toEqual(["budget_near", "announcement"]);
  });

  it("the create step makes a row pending only for a person with a live device, otherwise skipped", async () => {
    for (const [u, tokens] of [["p-mk-yes", ["tok-mk"]], ["p-mk-no", []]] as const) {
      await person(u, "Asia/Kolkata", [...tokens]);
      await run(`insert into accounts (id, user_id, name, type, created_at, updated_at) values ('acc-${u}', ?, 'Bank', 'bank', 1, 1)`, u);
      await run(`insert into categories (id, user_id, kind, name, created_at, updated_at) values ('cat-${u}', ?, 'expense', 'Bills', 1, 1)`, u);
      await run(
        `insert into recurring_series (id, user_id, type, amount, account_id, category_id, payee, every, unit, start_date, next_index, next_due, auto_post, created_at, updated_at) values ('s-${u}', ?, 'expense', 1000, 'acc-${u}', 'cat-${u}', 'Rent', 1, 'month', '2026-12-12', 0, '2026-12-12', 0, 1, 1)`,
        u,
      );
    }
    await createNotifications(DB, new Date(NOW));
    expect(await states("p-mk-yes")).toEqual(["pending"]);
    expect(await states("p-mk-no")).toEqual(["skipped"]);
  });
});

describe("the minute run", () => {
  it("is the cron expression in wrangler.jsonc", async () => {
    const { readFileSync } = await import("node:fs");
    expect(readFileSync(new URL("../../../wrangler.jsonc", import.meta.url).pathname, "utf8")).toContain(`"${PUSH_CRON}"`);
  });

  it("costs one D1 query when nothing is due (no sweep, no token), and two on a sweep minute", async () => {
    const idle = Date.parse("2026-12-11T04:03:00Z");
    const m = meter(DB);
    let fetches = 0;
    const counted = (async (...a: Parameters<typeof fetch>) => {
      fetches++;
      return google.fetch(...a);
    }) as typeof fetch;
    expect(await sendNotifications(m.DB, env, 0, idle, counted)).toMatchObject({ rows: 0, queries: 1, fetches: 0 });
    expect(m.queries).toBe(1);
    expect(fetches).toBe(0);
    m.reset();
    await sendNotifications(m.DB, env, 0, Date.parse("2026-12-11T04:10:00Z"), counted);
    expect(m.queries).toBe(2);
  });

  it("sends a due row in the next run, and the run after it sends nothing more", async () => {
    await person("p-min", "Asia/Kolkata", ["tok-min"]);
    await note("p-min");
    expect((await sendNotifications(DB, env, 0, NOW, google.fetch)).sent).toBe(1);
    const again = await sendNotifications(DB, env, 0, NOW + 60_000, google.fetch);
    expect(again.sent).toBe(0);
    expect(await states("p-min")).toEqual(["sent"]);
  });

  it("an urgent announcement goes out in quiet hours; a normal one waits", async () => {
    await person("p-urgent", "America/New_York", ["tok-urgent"]); // 23:00 there: quiet
    await note("p-urgent", { kind: "announcement", data: JSON.stringify({ announcementId: "a", urgent: true }) });
    await note("p-urgent", { kind: "announcement", data: JSON.stringify({ announcementId: "b" }) });
    const r = await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(r).toMatchObject({ sent: 1, delayed: 1 });
    expect(await states("p-urgent")).toEqual(["sent", "pending"]);
  });

  it("still respects an urgent row's daily cap", async () => {
    await person("p-urgent-cap", "Asia/Kolkata", ["tok-uc"]);
    for (let i = 0; i < 6; i++) await note("p-urgent-cap", { kind: "announcement", data: JSON.stringify({ announcementId: `a${i}`, urgent: true }) });
    await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(google.sent.filter((m) => m.data.kind === "announcement")).toHaveLength(4);
  });
});

describe("what a whole run costs", () => {
  it("stays within the subrequest limit with the create step's worst case and a full queue", async () => {
    const people = Array.from({ length: 30 }, (_, i) => `p-load-${i}`);
    for (const u of people) {
      await person(u, "Asia/Kolkata", [`tok-${u}-1`, `tok-${u}-2`]);
      await note(u);
    }
    forgetAccessToken();
    const m = meter(DB);
    let fetches = 0;
    const counted = (async (...args: Parameters<typeof fetch>) => {
      fetches++;
      return google.fetch(...args);
    }) as typeof fetch;
    const r = await sendNotifications(m.DB, env, NOTIFY_WORST_QUERIES, NOW, counted);
    expect(m.queries + fetches + NOTIFY_WORST_QUERIES).toBeLessThanOrEqual(SUBREQUEST_LIMIT);
    expect(fetches).toBeLessThanOrEqual(SEND_MAX + 1);
    expect(r.queries).toBe(m.queries);
    expect(r.fetches).toBe(fetches);
    // 20 sends cover 10 rows of two devices; the rest wait for the next run.
    expect(google.sent).toHaveLength(SEND_MAX);
    // Everything that is not a send (the rows, the access token's read, fetch and write, the final batch) fits SEND_OVERHEAD.
    expect(m.queries + fetches - google.sent.length).toBe(SEND_OVERHEAD);
  });

  it("sends nothing when the create step left no room", async () => {
    const r = await sendNotifications(DB, env, SUBREQUEST_LIMIT - SEND_OVERHEAD, NOW, google.fetch);
    expect(r).toMatchObject({ rows: 0, queries: 0, fetches: 0 });
  });
});

describe("with the create step", () => {
  it("a row the create step makes is pending and due now, and the next send step picks it up", async () => {
    await person("p-flow", "Asia/Kolkata", ["tok-flow"]);
    await run("insert into accounts (id, user_id, name, type, created_at, updated_at) values ('acc-flow', 'p-flow', 'Bank', 'bank', 1, 1)");
    await run("insert into categories (id, user_id, kind, name, created_at, updated_at) values ('cat-flow', 'p-flow', 'expense', 'Bills', 1, 1)");
    await run(
      "insert into recurring_series (id, user_id, type, amount, account_id, category_id, payee, every, unit, start_date, next_index, next_due, auto_post, created_at, updated_at) values ('s-flow', 'p-flow', 'expense', 1000, 'acc-flow', 'cat-flow', 'Rent', 1, 'month', '2026-12-12', 0, '2026-12-12', 0, 1, 1)",
    );
    const made = await createNotifications(DB, new Date(NOW));
    expect(made.created).toBeGreaterThanOrEqual(1);
    const mine = (await rowsOf("p-flow"))[0];
    expect(mine).toMatchObject({ push_state: "pending", deliver_after: NOW });
    const sent = await sendNotifications(DB, env, made.queries, NOW, google.fetch);
    expect(sent.sent).toBe(1);
    expect(google.sent.at(-1)?.data).toMatchObject({ kind: "bill_due", title: "Rent is due tomorrow", link: "/recurring" });
    expect(google.bodies.at(-1)).not.toMatch(/1000|10\.00|₹/);
  });

  it("the prune step removes devices unseen for 30 days", async () => {
    await person("p-prune", "Asia/Kolkata", ["tok-prune"]);
    await run("update push_endpoints set last_seen_at = ? where user_id = 'p-prune'", NOW - (ENDPOINT_KEEP_DAYS + 1) * 86_400_000);
    await createNotifications(DB, new Date(NOW));
    expect(await endpoints("p-prune")).toEqual([]);
  });
});

// push_note (migration 0021): why the send step holds or skipped a row, for the admin queue; cleared once sent.
describe("push_note", () => {
  const notes = async (user: string) => (await DB.prepare("select push_note from notifications where user_id = ? order by id").bind(user).all<{ push_note: string | null }>()).results.map((r) => r.push_note);

  it("quiet hours hold a row with 'quiet_hours', and sending it later clears the note", async () => {
    await person("n-quiet", "America/New_York", ["tok-nq"]);
    await note("n-quiet");
    await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(await notes("n-quiet")).toEqual(["quiet_hours"]);
    await sendNotifications(DB, env, 0, NOW + 9 * 3_600_000, google.fetch);
    expect(await states("n-quiet")).toEqual(["sent"]);
    expect(await notes("n-quiet")).toEqual([null]);
  });

  it("the daily cap: rows folded into the summary are skipped 'summarised'; rows held with no summary are pending 'daily_cap'", async () => {
    await person("n-cap", "Asia/Kolkata", ["tok-nc"]);
    for (let i = 0; i < 6; i++) await note("n-cap");
    await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(await notes("n-cap")).toEqual([null, null, null, null, "summarised", "summarised"]);
    for (let i = 0; i < 2; i++) await note("n-cap");
    await sendNotifications(DB, env, 0, NOW + 3_600_000, google.fetch);
    expect((await notes("n-cap")).slice(6)).toEqual(["daily_cap", "daily_cap"]);
    expect((await states("n-cap")).slice(6)).toEqual(["pending", "pending"]);
  });

  it("an outage, a 429 and a failed token exchange keep the row pending with 'retry'; a later send clears it", async () => {
    await person("n-down", "Asia/Kolkata", ["down-1"]);
    await person("n-busy", "Asia/Kolkata", ["busy-1"]);
    await person("n-auth", "Asia/Kolkata", ["tok-na"]);
    await note("n-down");
    await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(await notes("n-down")).toEqual(["retry"]);
    await DB.prepare("delete from notifications").run();
    await note("n-busy");
    await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(await notes("n-busy")).toEqual(["retry"]);
    await DB.prepare("delete from notifications").run();
    await note("n-auth");
    forgetAccessToken();
    await sendNotifications(DB, env, 0, NOW, (async () => new Response("{}", { status: 401 })) as unknown as typeof fetch);
    expect(await notes("n-auth")).toEqual(["retry"]);
    expect(await states("n-auth")).toEqual(["pending"]);
    await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(await states("n-auth")).toEqual(["sent"]);
    expect(await notes("n-auth")).toEqual([null]);
  });

  it("'no_device' for a person with no live endpoint (the read and the sweep) and for a device Google says is gone; 'stale' for old rows and past bills", async () => {
    await person("n-none", "Asia/Kolkata", []);
    await note("n-none");
    await person("n-dead", "Asia/Kolkata", ["dead-1"]);
    await note("n-dead");
    await person("n-old", "Asia/Kolkata", ["tok-no"]);
    await note("n-old", { createdAt: NOW - 3 * 86_400_000 });
    await note("n-old", { kind: "bill_due", data: JSON.stringify({ dueDate: "2026-12-10" }) });
    await person("n-read", "Asia/Kolkata", ["tok-nr"]);
    await note("n-read");
    await run("update notifications set read_at = 5 where user_id = 'n-read'");
    await sendNotifications(DB, env, 0, NOW, google.fetch);
    expect(await notes("n-none")).toEqual(["no_device"]);
    expect(await notes("n-dead")).toEqual(["no_device"]);
    expect(await notes("n-old")).toEqual(["stale", "stale"]);
    expect(await notes("n-read")).toEqual([null]);
  });

  it("without FCM secrets a row past two days is skipped 'stale'", async () => {
    await person("n-nokey", "Asia/Kolkata", ["tok-nk"]);
    await note("n-nokey", { createdAt: NOW - 3 * 86_400_000 });
    await sendNotifications(DB, {}, 0, NOW, google.fetch);
    expect(await notes("n-nokey")).toEqual(["stale"]);
  });
});
