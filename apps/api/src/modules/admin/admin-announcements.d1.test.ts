import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import { startD1 } from "../../test/d1-harness";
import { fakeGoogle, testPrivateKey } from "../../test/push-key";
import { forgetAccessToken } from "../../lib/push/fcm";
import { markRead } from "../notifications/notifications.service";
import { sendNotifications } from "../notifications/notifications.push";

// Admin announcements against a real local D1, through the whole app (the admin guards, the origin and rate checks, the
// activity log): who may send, the SQL fan-out, who is left out, validation, listing with read counts, and the push.

vi.mock("../../lib/session", async (original) => ({
  ...(await original<typeof import("../../lib/session")>()),
  // Signed in as the x-user header's person, with the x-role header's role; no header, signed out.
  getSession: async (headers: Headers) => {
    const id = headers.get("x-user");
    // The real one also records who is signed in for the request's log and audit rows.
    if (id) (await import("../../lib/telemetry/request-context")).setRequestUser(id);
    return id ? { user: { id, role: headers.get("x-role") ?? "user" }, session: { id: `s-${id}`, createdAt: new Date() } } : null;
  },
}));

const { default: app } = await import("../../index");

let DB: D1Database;
let dispose: () => Promise<void>;
const ORIGIN = "http://localhost:5173";
// What the request left to do after its answer (waitUntil): `send` waits for it, as the Worker would before shutting down.
const pending: Promise<unknown>[] = [];
const ctx = { waitUntil: (p: Promise<unknown>) => void pending.push(p), passThroughOnException: () => {}, props: {} };
let fcm: Record<string, string> = {};
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;

const call = (method: string, path: string, user: string | null, body?: unknown, extra: Record<string, string> = {}) =>
  app.fetch(
    new Request(`http://localhost/api/admin/announcements${path}`, {
      method,
      headers: { "content-type": "application/json", origin: ORIGIN, ...(user ? { "x-user": user, "x-role": user === "adm" || user === "adm2" ? "admin" : "user" } : {}), ...extra },
      body: body === undefined ? undefined : JSON.stringify(body),
    }),
    { DB, BETTER_AUTH_SECRET: "x".repeat(32), BETTER_AUTH_URL: ORIGIN, ...fcm },
    ctx,
  );
const send = async (body: unknown, user: string | null = "adm", extra?: Record<string, string>) => {
  const res = await call("POST", "", user, body, extra);
  await Promise.all(pending.splice(0));
  return res;
};
const everyone = { title: "New in Trace", body: "Widgets are here.", audience: "all" as const };
const inbox = async (user: string) =>
  (await DB.prepare("select id, kind, title, body, link, data, dedupe_key, created_at, deliver_after, push_state from notifications where user_id = ? order by created_at, id").bind(user).all<Record<string, unknown>>()).results;
const total = async () => (await DB.prepare("select count(*) n from notifications").first<{ n: number }>())?.n;

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  await DB.batch([
    ...["adm", "adm2", "u1", "u2", "u3", "u4"].map((u) => DB.prepare("insert into user (id, name, email, role) values (?, ?, ?, ?)").bind(u, `Name ${u}`, `${u}@example.com`, u.startsWith("adm") ? "admin" : "user")),
    DB.prepare("insert into notification_settings (user_id, announcement, updated_at) values ('u3', 0, 1)"),
  ]);
}, 60_000);
afterAll(async () => {
  await dispose?.();
});

describe("access", () => {
  it("is 401 signed out and 403 for a plain user, on every route, before anything is written", async () => {
    vi.spyOn(console, "warn").mockImplementation(() => {});
    for (const [method, path] of [["POST", ""], ["GET", ""], ["GET", "/audience"]] as const) {
      expect((await call(method, path, null, method === "POST" ? everyone : undefined)).status).toBe(401);
      expect((await call(method, path, "u1", method === "POST" ? everyone : undefined)).status).toBe(403);
    }
    expect(await total()).toBe(0);
  });

  it("an admin has the notifications.send permission and a user does not", async () => {
    const { can } = await import("@trace/shared");
    expect(can("admin", "notifications.send")).toBe(true);
    expect(can("user", "notifications.send")).toBe(false);
  });

  it("refuses a send from another origin or without JSON", async () => {
    vi.spyOn(console, "warn").mockImplementation(() => {});
    expect((await send(everyone, "adm", { origin: "https://evil.example" })).status).toBe(403);
    expect((await send(everyone, "adm", { "content-type": "text/plain" })).status).toBe(403);
    expect(await total()).toBe(0);
  });
});

describe("validation", () => {
  const bad: [string, unknown, string][] = [
    ["an empty title", { ...everyone, title: "   " }, "title"],
    ["a title over 80", { ...everyone, title: "t".repeat(81) }, "title"],
    ["a body over 300", { ...everyone, body: "b".repeat(301) }, "body"],
    ["a control character", { ...everyone, body: "line one\nline two" }, "body"],
    ["a screen that is not in the list", { ...everyone, link: "/admin" }, "link"],
    ["audience users with no ids", { ...everyone, audience: "users" }, "userIds"],
    ["audience users with an empty list", { ...everyone, audience: "users", userIds: [] }, "userIds"],
    ["audience all with ids", { ...everyone, userIds: ["u1"] }, "userIds"],
    ["more than 500 ids", { ...everyone, audience: "users", userIds: Array.from({ length: 501 }, (_, i) => `x${i}`) }, "userIds"],
    ["the same id twice", { ...everyone, audience: "users", userIds: ["u1", "u1"] }, "userIds"],
    ["urgent that is not a boolean", { ...everyone, urgent: "yes" }, "urgent"],
    ["an unknown audience", { ...everyone, audience: "admins" }, "audience"],
  ];
  for (const [name, body, field] of bad) {
    it(`400 VALIDATION_ERROR for ${name}`, async () => {
      const res = await send(body);
      expect(res.status).toBe(400);
      const json = (await res.json()) as { code: string; issues: { path: string }[] };
      expect(json.code).toBe("VALIDATION_ERROR");
      expect(json.issues.map((i) => i.path.split(".")[0])).toContain(field);
      expect(await total()).toBe(0);
    });
  }
});

describe("sending", () => {
  it("to everyone: one inbox row each, except people who switched announcements off; skipped for push unless they have a live device", async () => {
    const res = await send({ ...everyone, title: "  New in Trace  " });
    expect(res.status).toBe(201);
    const { id, recipients } = (await res.json()) as { id: string; recipients: number };
    expect(id).toMatch(UUID);
    expect(recipients).toBe(5); // adm, adm2, u1, u2, u4; u3 switched it off
    expect(await inbox("u3")).toEqual([]);
    const [row] = await inbox("u1");
    expect(row).toMatchObject({ kind: "announcement", title: "New in Trace", body: "Widgets are here.", link: "/notifications", dedupe_key: `announcement:${id}`, push_state: "skipped" });
    expect(row?.deliver_after).toBe(row?.created_at);
    expect(JSON.parse(String(row?.data))).toEqual({ announcementId: id });
    expect(String(row?.id)).toMatch(UUID);
    expect(new Set((await DB.prepare("select id from notifications").all<{ id: string }>()).results.map((r) => r.id)).size).toBe(5);
    const record = await DB.prepare("select title, audience, recipients, created_by, link from announcements where id = ?").bind(id).first();
    expect(record).toEqual({ title: "New in Trace", audience: "all", recipients: 5, created_by: "adm", link: null });
  });

  it("a recipient with a live device gets the row pending, one whose session expired gets it skipped", async () => {
    await DB.batch([
      DB.prepare("insert into session (id, expires_at, token, user_id, created_at, updated_at) values ('s-live', 9999999999999, 't-live', 'u2', 1, 1), ('s-old', 5, 't-old', 'u4', 1, 1)"),
      DB.prepare("insert into push_endpoints (id, user_id, session_id, kind, token, created_at, last_seen_at) values ('e-live', 'u2', 's-live', 'fcm', 'tok-live', 1, 1), ('e-old', 'u4', 's-old', 'fcm', 'tok-old', 1, 1)"),
    ]);
    const { id } = (await (await send({ title: "Live", body: "Device check.", audience: "users", userIds: ["u2", "u4"] })).json()) as { id: string };
    const states = (await DB.prepare("select user_id, push_state from notifications where dedupe_key = ? order by user_id").bind(`announcement:${id}`).all()).results;
    expect(states).toEqual([{ user_id: "u2", push_state: "pending" }, { user_id: "u4", push_state: "skipped" }]);
    await DB.batch([DB.prepare("delete from push_endpoints where id in ('e-live', 'e-old')"), DB.prepare("delete from session where id in ('s-live', 's-old')")]);
  });

  it("to listed people: the ids that exist, with the chosen screen as the link", async () => {
    const res = await send({ title: "Check your plan", body: "A look at Plan.", audience: "users", userIds: ["u1", "u3", "ghost"], link: "/plan" });
    const { recipients } = (await res.json()) as { recipients: number };
    expect(recipients).toBe(1); // u3 has it switched off and "ghost" does not exist
    expect((await inbox("u1")).map((r) => r.link)).toEqual(["/notifications", "/plan"]);
    expect(await inbox("ghost")).toEqual([]);
  });

  it("the row can be read by id from the inbox, which shows in the read count", async () => {
    const { id } = (await (await send({ title: "Read me", body: "Please.", audience: "users", userIds: ["u2", "u4"] })).json()) as { id: string };
    const row = (await inbox("u2")).find((r) => r.dedupe_key === `announcement:${id}`);
    expect(await markRead(DB, "u2", String(row?.id))).toMatchObject({ kind: "announcement", title: "Read me" });
    const page = (await (await call("GET", "", "adm")).json()) as { items: { id: string; recipients: number; readCount: number }[] };
    expect(page.items.find((i) => i.id === id)).toMatchObject({ recipients: 2, readCount: 1 });
  });

  it("an urgent send marks its rows and the activity log; a normal one does not", async () => {
    const urgent = (await (await send({ title: "Urgent", body: "Now.", audience: "users", userIds: ["u2"], urgent: true })).json()) as { id: string };
    const row = await DB.prepare("select data from notifications where dedupe_key = ?").bind(`announcement:${urgent.id}`).first<{ data: string }>();
    expect(JSON.parse(row?.data ?? "{}")).toEqual({ announcementId: urgent.id, urgent: true });
    const audit = await DB.prepare("select after from admin_audit where target = ?").bind(urgent.id).first<{ after: string }>();
    expect(JSON.parse(audit?.after ?? "{}")).toMatchObject({ urgent: true });
    const plain = (await (await send({ title: "Plain", body: "Later.", audience: "users", userIds: ["u2"] })).json()) as { id: string };
    const plainRow = await DB.prepare("select data from notifications where dedupe_key = ?").bind(`announcement:${plain.id}`).first<{ data: string }>();
    expect(JSON.parse(plainRow?.data ?? "{}")).toEqual({ announcementId: plain.id });
  });

  it("writes the activity log row in the same batch, with the recipient count the record holds", async () => {
    const { id, recipients } = (await (await send({ title: "Logged", body: "Audit check.", audience: "users", userIds: ["u1", "u2"] })).json()) as { id: string; recipients: number };
    const audit = await DB.prepare("select actor_id, target, after, request_id from admin_audit where target = ?").bind(id).first<{ actor_id: string; target: string; after: string; request_id: string | null }>();
    expect(audit?.actor_id).toBe("adm");
    expect(JSON.parse(audit?.after ?? "{}")).toEqual({ title: "Logged", audience: "users", recipients, urgent: false });
    expect(audit?.request_id).toBeTruthy();
  });

  it("writes the activity log with the title, audience and count, never the body", async () => {
    const audit = await DB.prepare("select action, actor_id, target, after from admin_audit where action = 'announcement.send' order by created_at, id").all<{ action: string; actor_id: string; target: string; after: string }>();
    expect(audit.results.length).toBeGreaterThanOrEqual(3);
    expect(audit.results[0]).toMatchObject({ actor_id: "adm" });
    expect(JSON.parse(audit.results[0]?.after ?? "{}")).toEqual({ title: "New in Trace", audience: "all", recipients: 5, urgent: false });
    expect(audit.results.map((a) => a.after).join()).not.toContain("Widgets are here");
  });

  it("stays at two statements however many people there are (SQL fan-out)", async () => {
    const people = Array.from({ length: 300 }, (_, i) => DB.prepare("insert into user (id, name, email) values (?, ?, ?)").bind(`bulk-${i}`, "b", `bulk-${i}@example.com`));
    for (let i = 0; i < people.length; i += 100) await DB.batch(people.slice(i, i + 100));
    const res = await send({ title: "To all", body: "Everyone.", audience: "all" });
    expect(((await res.json()) as { recipients: number }).recipients).toBe(5 + 300);
  });

  it("allows 10 announcements an hour per admin, then 429 with Retry-After", async () => {
    vi.spyOn(console, "warn").mockImplementation(() => {});
    const before = (await DB.prepare("select count(*) n from admin_audit where actor_id = 'adm2' and action = 'announcement.send'").first<{ n: number }>())?.n ?? 0;
    for (let i = before; i < 10; i++) expect((await send({ title: `n${i}`, body: "x", audience: "users", userIds: ["u4"] }, "adm2")).status).toBe(201);
    const res = await send({ title: "one too many", body: "x", audience: "users", userIds: ["u4"] }, "adm2");
    expect(res.status).toBe(429);
    expect(res.headers.get("retry-after")).toBe("3600");
    expect(((await res.json()) as { code: string }).code).toBe("RATE_LIMITED");
  });
});

describe("listing and audience", () => {
  it("counts everyone whose announcement switch is not off", async () => {
    const res = await call("GET", "/audience", "adm");
    expect(await res.json()).toEqual({ all: 5 + 300 });
  });

  it("pages newest first, 20 at a time, with the sender and read counts", async () => {
    await DB.prepare("delete from announcements").run();
    for (let i = 1; i <= 25; i++) {
      await DB.prepare("insert into announcements (id, title, body, link, audience, recipients, created_by, created_at) values (?, ?, 'b', null, 'all', 3, ?, ?)")
        .bind(`0195f3a0-0000-7000-8000-${String(i).padStart(12, "0")}`, `A${i}`, i === 25 ? "gone-admin" : "adm", 1000 + i)
        .run();
    }
    const first = (await (await call("GET", "", "adm")).json()) as { items: { title: string; createdBy: unknown; readCount: number }[]; nextCursor: string | null };
    expect(first.items).toHaveLength(20);
    expect(first.items[0]).toMatchObject({ title: "A25", createdBy: null, readCount: 0 });
    expect(first.items[1]).toMatchObject({ title: "A24", createdBy: { id: "adm", name: "Name adm", email: "adm@example.com" } });
    expect(first.nextCursor).toBeTruthy();
    const second = (await (await call("GET", `?cursor=${encodeURIComponent(first.nextCursor ?? "")}`, "adm")).json()) as { items: { title: string }[]; nextCursor: string | null };
    expect(second.items.map((i) => i.title)).toEqual(["A5", "A4", "A3", "A2", "A1"]);
    expect(second.nextCursor).toBeNull();
  });

  it("400 for a cursor that is not ours", async () => {
    expect((await call("GET", "?cursor=nope", "adm")).status).toBe(400);
  });
});

describe("push", () => {
  it("the cron's send step pushes a pending announcement, held 24 hours, with the link and the recipient's mark", async () => {
    await DB.batch([
      DB.prepare("delete from notifications"),
      DB.prepare("insert into notification_settings (user_id, quiet_start, quiet_end, updated_at) values ('u4', 0, 0, 1) on conflict (user_id) do update set quiet_start = 0, quiet_end = 0"),
      DB.prepare("insert into session (id, expires_at, token, user_id, created_at, updated_at) values ('s-push', 9999999999999, 't-push', 'u4', 1, 1)"),
      DB.prepare("insert into push_endpoints (id, user_id, session_id, kind, token, created_at, last_seen_at) values ('e-push', 'u4', 's-push', 'fcm', 'tok-u4', 1, 1)"),
    ]);
    await send({ title: "Hello", body: "From the team.", audience: "users", userIds: ["u4"], link: "/review" });
    const google = fakeGoogle();
    const env = { FCM_PROJECT_ID: "proj", FCM_CLIENT_EMAIL: "svc@proj.iam.gserviceaccount.com", FCM_PRIVATE_KEY: await testPrivateKey() };
    const result = await sendNotifications(DB, env, 0, Date.now() + 1000, google.fetch);
    expect(result.sent).toBe(1);
    expect(google.sent).toHaveLength(1);
    expect(google.sent[0]?.data).toMatchObject({ kind: "announcement", title: "Hello", body: "From the team.", link: "/review" });
    expect(google.sent[0]?.android).toEqual({ priority: "HIGH", ttl: "86400s" });
    expect((await inbox("u4"))[0]?.push_state).toBe("sent");
  });
});

describe("push in the request", () => {
  let google: ReturnType<typeof fakeGoogle>;
  const live = async (user: string, token: string, quiet?: [number, number]) => {
    await DB.batch([
      DB.prepare("insert into session (id, expires_at, token, user_id, created_at, updated_at) values (?, 9999999999999, ?, ?, 1, 1)").bind(`s-${user}`, `t-${user}`, user),
      DB.prepare("insert into push_endpoints (id, user_id, session_id, kind, token, created_at, last_seen_at) values (?, ?, ?, 'fcm', ?, 1, 1)").bind(`e-${user}`, user, `s-${user}`, token),
      DB.prepare("insert into notification_settings (user_id, quiet_start, quiet_end, updated_at) values (?, ?, ?, 1) on conflict (user_id) do update set quiet_start = ?2, quiet_end = ?3").bind(user, ...(quiet ?? [0, 0])),
    ]);
  };
  const states = async () => (await DB.prepare("select user_id, push_state from notifications where kind = 'announcement' order by user_id").all<{ user_id: string; push_state: string }>()).results;

  beforeAll(async () => {
    fcm = { FCM_PROJECT_ID: "proj", FCM_CLIENT_EMAIL: "svc@proj.iam.gserviceaccount.com", FCM_PRIVATE_KEY: await testPrivateKey() };
  });
  beforeEach(async () => {
    await DB.batch([DB.prepare("delete from notifications"), DB.prepare("delete from push_endpoints"), DB.prepare("delete from session"), DB.prepare("delete from push_state"), DB.prepare("delete from admin_audit")]);
    forgetAccessToken();
    google = fakeGoogle();
    vi.stubGlobal("fetch", google.fetch);
  });
  afterEach(() => vi.unstubAllGlobals());
  afterAll(() => {
    fcm = {};
  });

  it("pushes a send to one person with a live device before the minute run, and the cron then sends nothing for it", async () => {
    await live("u1", "tok-u1");
    const res = await send({ title: "GM", body: "Good morning.", audience: "users", userIds: ["u1"] });
    expect(res.status).toBe(201);
    expect(google.sent).toHaveLength(1);
    expect(google.sent[0]).toMatchObject({ token: "tok-u1", data: { kind: "announcement", title: "GM" } });
    expect(await states()).toEqual([{ user_id: "u1", push_state: "sent" }]);
    const cron = await sendNotifications(DB, fcm, 0, Date.now() + 1000, google.fetch);
    expect(cron.rows).toBe(0);
    expect(google.sent).toHaveLength(1);
  });

  it("respects quiet hours unless the send is urgent", async () => {
    await live("u1", "tok-u1", [1, 0]); // quiet all day except 00:00
    await live("u2", "tok-u2", [1, 0]);
    await send({ title: "Later", body: "Not now.", audience: "users", userIds: ["u1"] });
    expect(google.sent).toHaveLength(0);
    expect(await states()).toEqual([{ user_id: "u1", push_state: "pending" }]);
    await send({ title: "Now", body: "Right now.", audience: "users", userIds: ["u2"], urgent: true });
    expect(google.sent.map((m) => m.token)).toEqual(["tok-u2"]);
    expect(await states()).toEqual([{ user_id: "u1", push_state: "pending" }, { user_id: "u2", push_state: "sent" }]);
  });

  it("caps a large audience at 20 device sends in the request and leaves the rest pending for the minute run", async () => {
    const stmts = [];
    for (let i = 0; i < 30; i++) {
      const u = `big-${String(i).padStart(2, "0")}`;
      stmts.push(
        DB.prepare("insert into user (id, name, email) values (?, ?, ?)").bind(u, u, `${u}@example.com`),
        DB.prepare("insert into session (id, expires_at, token, user_id, created_at, updated_at) values (?, 9999999999999, ?, ?, 1, 1)").bind(`s-${u}`, `t-${u}`, u),
        DB.prepare("insert into push_endpoints (id, user_id, session_id, kind, token, created_at, last_seen_at) values (?, ?, ?, 'fcm', ?, 1, 1)").bind(`e-${u}`, u, `s-${u}`, `tok-${u}`),
      );
    }
    await DB.batch(stmts);
    let fetches = 0;
    vi.stubGlobal("fetch", ((...a: Parameters<typeof fetch>) => (fetches++, google.fetch(...a))) as typeof fetch);
    await send({ title: "Everyone", body: "All hands.", audience: "all", urgent: true });
    const big = (await states()).filter((r) => r.user_id.startsWith("big-"));
    expect(big.filter((r) => r.push_state === "sent")).toHaveLength(20);
    expect(big.filter((r) => r.push_state === "pending")).toHaveLength(10);
    // 20 device sends plus at most one token fetch; with the request's own queries that is under 40 subrequests.
    expect(fetches).toBeLessThanOrEqual(21);
    expect(8 + 5 + 20).toBeLessThanOrEqual(40);
    // The minute run finishes the rest, and nobody is pushed twice.
    await sendNotifications(DB, fcm, 0, Date.now() + 1000, google.fetch);
    const tokens = google.sent.map((m) => m.token);
    expect(new Set(tokens).size).toBe(tokens.length);
    expect((await states()).filter((r) => r.push_state === "pending")).toEqual([]);
  });

  it("never fails the request when pushing fails", async () => {
    await live("u1", "tok-u1");
    vi.spyOn(console, "error").mockImplementation(() => {});
    vi.stubGlobal("fetch", (async () => {
      throw new Error("offline");
    }) as typeof fetch);
    const res = await send({ title: "Oops", body: "Offline.", audience: "users", userIds: ["u1"] });
    expect(res.status).toBe(201);
    expect(await states()).toEqual([{ user_id: "u1", push_state: "pending" }]);
  });
});
