import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, afterEach, beforeAll, describe, expect, it, vi } from "vitest";
import { pushUserMark } from "@trace/shared/push-user-mark";
import { forgetAccessToken } from "../../lib/push/fcm";
import { startD1 } from "../../test/d1-harness";
import { fakeGoogle, testPrivateKey } from "../../test/push-key";

// Push endpoint routes (ADR 0038, release 2) against a real local D1: sign-in needed, one device per session, a token
// that moves between people, the 10-device cap, the hourly limits, and no token in any answer.

vi.mock("../../lib/session", async (original) => {
  const real = await original<typeof import("../../lib/session")>();
  // Signed in as the x-user header's person, on the x-session header's session; no header, no sign-in.
  const requireAuth: typeof real.requireAuth = () => async (c, next) => {
    const id = c.req.header("x-user");
    if (!id) return c.json({ code: "UNAUTHORIZED", message: "Please sign in." }, 401);
    c.set("user", { id } as never);
    c.set("session", { id: c.req.header("x-session") } as never);
    await next();
  };
  return { ...real, requireAuth };
});

const { notificationsRoutes } = await import("./notifications.routes");

let DB: D1Database;
let dispose: () => Promise<void>;
let env: Record<string, unknown>;
const SECRET = "secret-token-value-1234567890";

const call = (method: string, path: string, user: string | null, session: string, body?: unknown, extra: Record<string, unknown> = {}) =>
  notificationsRoutes.request(
    `/notifications${path}`,
    { method, headers: { "content-type": "application/json", ...(user ? { "x-user": user } : {}), "x-session": session }, body: body === undefined ? undefined : JSON.stringify(body) },
    { DB, BETTER_AUTH_URL: "http://localhost:5173", ...env, ...extra },
  );
const put = (user: string, session: string, token: string, label?: string) => call("PUT", "/endpoints", user, session, { kind: "fcm", token, label });
const rows = async (user: string) =>
  (await DB.prepare("select token, session_id, label, last_seen_at, fail_count from push_endpoints where user_id = ? order by created_at, id").bind(user).all<{ token: string; session_id: string; label: string | null; last_seen_at: number; fail_count: number }>()).results;

async function person(user: string, sessions = 1) {
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, ?, ?)").bind(user, user, `${user}@example.com`),
    ...Array.from({ length: sessions }, (_, i) =>
      DB.prepare("insert into session (id, expires_at, token, user_id, created_at, updated_at) values (?, 9999999999999, ?, ?, 1, 1)").bind(`${user}-s${i + 1}`, `${user}-t${i + 1}`, user),
    ),
  ]);
}

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  env = { FCM_PROJECT_ID: "proj", FCM_CLIENT_EMAIL: "svc@proj.iam.gserviceaccount.com", FCM_PRIVATE_KEY: await testPrivateKey() };
  for (const u of ["a", "b", "limit-reg", "limit-test", "cap", "t1", "t2", "t3"]) await person(u, u === "cap" ? 11 : 1);
}, 60_000);
afterAll(async () => {
  await dispose?.();
});
afterEach(() => {
  vi.unstubAllGlobals();
  forgetAccessToken();
});

describe("PUT /notifications/endpoints", () => {
  it("needs a sign-in", async () => {
    expect((await call("PUT", "/endpoints", null, "a-s1", { kind: "fcm", token: "x" })).status).toBe(401);
  });

  it("registers this session's device with 204 and an empty body, and refreshes it on a repeat", async () => {
    const first = await put("a", "a-s1", SECRET, "Pixel 8");
    expect(first.status).toBe(204);
    expect(await first.text()).toBe("");
    const [row] = await rows("a");
    expect(row).toMatchObject({ token: SECRET, session_id: "a-s1", label: "Pixel 8", fail_count: 0 });
    await DB.prepare("update push_endpoints set fail_count = 3, last_seen_at = 1 where user_id = 'a'").run();
    expect((await put("a", "a-s1", SECRET, "Pixel 8 Pro")).status).toBe(204);
    const after = await rows("a");
    expect(after).toHaveLength(1);
    expect(after[0]?.last_seen_at).toBeGreaterThan(1);
    expect(after[0]).toMatchObject({ fail_count: 0, label: "Pixel 8 Pro" });
  });

  it("answers 401 UNAUTHORIZED when the session was revoked a moment ago (the foreign key refuses it)", async () => {
    await person("revoked");
    await DB.prepare("delete from session where id = 'revoked-s1'").run();
    const res = await put("revoked", "revoked-s1", "revoked-token");
    expect(res.status).toBe(401);
    expect(await res.json()).toEqual({ code: "UNAUTHORIZED", message: "Please sign in." });
    expect(await rows("revoked")).toEqual([]);
  });

  it("replaces the session's old token when the phone rotates it", async () => {
    await put("a", "a-s1", "rotated-token");
    expect((await rows("a")).map((r) => r.token)).toEqual(["rotated-token"]);
  });

  it("moves a token that another person registered to the new person and session", async () => {
    await put("a", "a-s1", "shared-phone");
    await put("b", "b-s1", "shared-phone");
    expect((await rows("a")).map((r) => r.token)).not.toContain("shared-phone");
    expect(await rows("b")).toMatchObject([{ token: "shared-phone", session_id: "b-s1" }]);
  });

  it("refuses a token that is empty or too long, and any kind but fcm, with VALIDATION_ERROR", async () => {
    for (const body of [{ kind: "fcm", token: "  " }, { kind: "fcm", token: "x".repeat(4097) }, { kind: "webpush", token: "x" }, { kind: "fcm", token: "x", label: "y".repeat(61) }]) {
      const res = await call("PUT", "/endpoints", "a", "a-s1", body);
      expect(res.status).toBe(400);
      expect(((await res.json()) as { code: string }).code).toBe("VALIDATION_ERROR");
    }
  });

  it("keeps at most 10 devices a person, dropping the one seen longest ago", async () => {
    for (let i = 1; i <= 10; i++) {
      await DB.prepare("insert into push_endpoints (id, user_id, session_id, kind, token, created_at, last_seen_at) values (?, 'cap', ?, 'fcm', ?, ?, ?)").bind(`cap-e${i}`, `cap-s${i}`, `cap-token-${i}`, i, i).run();
    }
    expect((await put("cap", "cap-s11", "cap-token-11")).status).toBe(204);
    const tokens = (await rows("cap")).map((r) => r.token);
    expect(tokens).toHaveLength(10);
    expect(tokens).not.toContain("cap-token-1");
  });

  it("allows 10 an hour per person, then 429 RATE_LIMITED with Retry-After", async () => {
    for (let i = 1; i <= 10; i++) expect((await put("limit-reg", "limit-reg-s1", `lr-${i}`)).status).toBe(204);
    const res = await put("limit-reg", "limit-reg-s1", "lr-11");
    expect(res.status).toBe(429);
    expect(((await res.json()) as { code: string }).code).toBe("RATE_LIMITED");
    expect(Number(res.headers.get("retry-after"))).toBeGreaterThan(0);
  });
});

describe("DELETE /notifications/endpoints/current", () => {
  it("needs a sign-in", async () => {
    expect((await call("DELETE", "/endpoints/current", null, "t1-s1")).status).toBe(401);
  });

  it("removes this session's devices only, and a second call is still 204", async () => {
    await person("multi", 2);
    await put("multi", "multi-s1", "multi-token-1");
    await put("multi", "multi-s2", "multi-token-2");
    const res = await call("DELETE", "/endpoints/current", "multi", "multi-s1");
    expect(res.status).toBe(204);
    expect(await res.text()).toBe("");
    expect((await rows("multi")).map((r) => r.token)).toEqual(["multi-token-2"]);
    expect((await call("DELETE", "/endpoints/current", "multi", "multi-s1")).status).toBe(204);
  });

  it("does not touch another person's device", async () => {
    await put("t1", "t1-s1", "t1-token");
    await call("DELETE", "/endpoints/current", "t2", "t1-s1");
    expect(await rows("t1")).toHaveLength(1);
  });

  it("a deleted session takes its devices with it (the cascade sign-out relies on)", async () => {
    await person("gone");
    await put("gone", "gone-s1", "gone-token");
    await DB.prepare("delete from session where id = 'gone-s1'").run();
    expect(await rows("gone")).toEqual([]);
  });

  it("deleting the account removes its devices", async () => {
    await person("leaving");
    await put("leaving", "leaving-s1", "leaving-token");
    await DB.prepare("delete from user where id = 'leaving'").run();
    expect(await DB.prepare("select count(*) n from push_endpoints where user_id = 'leaving'").first<{ n: number }>()).toEqual({ n: 0 });
  });
});

describe("POST /notifications/test", () => {
  it("needs a sign-in", async () => {
    expect((await call("POST", "/test", null, "t1-s1")).status).toBe(401);
  });

  it("is 503 PUSH_NOT_CONFIGURED without the FCM secrets", async () => {
    const res = await call("POST", "/test", "t1", "t1-s1", undefined, { FCM_PRIVATE_KEY: undefined });
    expect(res.status).toBe(503);
    expect(((await res.json()) as { code: string }).code).toBe("PUSH_NOT_CONFIGURED");
  });

  it("sends 'Notifications work' to the caller's devices only, makes no inbox row, and returns no token", async () => {
    const google = fakeGoogle();
    vi.stubGlobal("fetch", google.fetch);
    await put("t2", "t2-s1", "t2-token");
    await DB.prepare("insert into push_endpoints (id, user_id, session_id, kind, token, created_at, last_seen_at) values ('t2-dead', 't2', 't2-s1', 'fcm', 'dead-t2', 1, 1)").run();
    await put("b", "b-s1", "someone-elses");
    const res = await call("POST", "/test", "t2", "t2-s1");
    expect(res.status).toBe(200);
    const text = await res.text();
    expect(JSON.parse(text)).toEqual({ devices: 2, sent: 1 });
    expect(text).not.toContain("t2-token");
    expect(google.sent.map((m) => m.token).sort()).toEqual(["dead-t2", "t2-token"]);
    expect(google.sent[0]?.data).toEqual({ id: "test", kind: "test", title: "Notifications work", body: "Push is set up on this phone.", link: "/notifications", u: await pushUserMark("t2") });
    expect((await DB.prepare("select count(*) n from notifications").first<{ n: number }>())?.n).toBe(0);
    // The token Google called gone is deleted; the working one stays.
    expect((await rows("t2")).map((r) => r.token)).toEqual(["t2-token"]);
  });

  it("answers 200 with zero devices when the caller has none", async () => {
    vi.stubGlobal("fetch", fakeGoogle().fetch);
    const res = await call("POST", "/test", "t3", "t3-s1");
    expect(await res.json()).toEqual({ devices: 0, sent: 0 });
  });

  it("is 503 PUSH_UNAVAILABLE when Google refuses the server's credentials", async () => {
    vi.stubGlobal("fetch", (async () => new Response("{}", { status: 401 })) as unknown as typeof fetch);
    await put("t3", "t3-s1", "t3-token");
    await DB.prepare("delete from push_state").run();
    const res = await call("POST", "/test", "t3", "t3-s1");
    expect(res.status).toBe(503);
    expect(((await res.json()) as { code: string }).code).toBe("PUSH_UNAVAILABLE");
  });

  it("allows 3 an hour per person, then 429", async () => {
    vi.stubGlobal("fetch", fakeGoogle().fetch);
    for (let i = 0; i < 3; i++) expect((await call("POST", "/test", "limit-test", "limit-test-s1")).status).toBe(200);
    expect((await call("POST", "/test", "limit-test", "limit-test-s1")).status).toBe(429);
  });
});
