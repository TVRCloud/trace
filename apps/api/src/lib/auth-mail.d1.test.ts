/// <reference types="node" />
import { mkdtempSync, readFileSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { D1Database } from "@cloudflare/workers-types";
import { getPlatformProxy } from "wrangler";
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import type { Bindings } from "../env";
import { createAuth } from "./auth";
import type { MailMessage } from "./mail/transport";
import { secureAuthResponse } from "./session";

// Password reset and email verification through the real Better Auth instance
// on a real local D1 (ADR 0034). Mail is captured instead of sent; no server.

const sent: MailMessage[] = [];
vi.mock("./mail/transport", async (importOriginal) => ({
  ...(await importOriginal<typeof import("./mail/transport")>()),
  sendMail: async (_env: unknown, message: MailMessage) => void sent.push(message),
}));

const DRIZZLE = join(import.meta.dirname, "../../drizzle");
const ORIGIN = "http://localhost:5173";
const PASSWORD = "correct-horse-battery";

let dir: string;
let dispose: () => Promise<void>;
let DB: D1Database;
let env: Bindings;

beforeAll(async () => {
  dir = mkdtempSync(join(tmpdir(), "trace-d1-"));
  const proxy = await getPlatformProxy<{ DB: D1Database }>({ configPath: join(DRIZZLE, "../wrangler.jsonc"), persist: { path: dir } });
  DB = proxy.env.DB;
  dispose = proxy.dispose;
  for (const file of readdirSync(DRIZZLE).filter((f) => f.endsWith(".sql")).sort()) {
    for (const sql of readFileSync(join(DRIZZLE, file), "utf8").split("--> statement-breakpoint")) if (sql.trim()) await DB.prepare(sql).run();
  }
  env = {
    DB,
    BETTER_AUTH_SECRET: "test-secret-at-least-32-characters-long",
    BETTER_AUTH_URL: ORIGIN,
    GMAIL_USER: "trace@gmail.com",
    GMAIL_APP_PASSWORD: "test-app-password",
  } as unknown as Bindings;
}, 60_000);

afterAll(async () => {
  await dispose?.();
  rmSync(dir, { recursive: true, force: true });
});

beforeEach(() => {
  sent.length = 0;
  vi.spyOn(console, "log").mockImplementation(() => {});
  vi.spyOn(console, "warn").mockImplementation(() => {});
});

// A new address per call unless given: these routes are rate limited per address.
let ip = 0;
const request = async (method: "GET" | "POST", path: string, body?: unknown, cookie = "", address?: string) => {
  const url = path.startsWith("http") ? path : `${ORIGIN}/api/auth${path}`;
  const req = new Request(url, {
    method,
    redirect: "manual",
    headers: { "content-type": "application/json", origin: ORIGIN, cookie, "cf-connecting-ip": address ?? `203.0.113.${(ip += 1)}` },
    ...(method === "POST" ? { body: JSON.stringify(body) } : {}),
  });
  return secureAuthResponse(new URL(url).pathname, await createAuth(env).handler(req));
};
const post = (path: string, body: unknown, cookie = "", address?: string) => request("POST", path, body, cookie, address);
const cookieOf = (res: Response) => res.headers.getSetCookie().map((c) => c.split(";")[0]).join("; ");
const signUp = async (email: string) => {
  const res = await post("/sign-up/email", { name: "Test", email, password: PASSWORD });
  expect(res.status).toBe(200);
  return cookieOf(res);
};
const verified = async (email: string) =>
  (await DB.prepare("select email_verified v from user where email = ?").bind(email).first<{ v: number }>())?.v;
/** Mail goes out in the background (waitUntil in production): wait for it here. */
const settle = () => new Promise((r) => setTimeout(r, 50));
/** Moves every mail gap (lib/mail/deliver.ts, 1 minute) into the past, as if the person waited. */
const passGap = () => DB.prepare("update rate_limit set last_request = last_request - 61000 where key like 'mail:%:cooldown:%'").run();
const tokenIn = (message: MailMessage, name = "token") => new URL(message.text.match(/https?:\/\/\S+/)![0]).searchParams.get(name)!;

describe("sign-up and email verification", () => {
  it("sends one verification email on sign-up, linking to the verify route that lands on /verify-email", async () => {
    await signUp("new@example.com");
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    const [mail] = sent;
    expect(mail!.to).toBe("new@example.com");
    expect(mail!.subject).toBe("Verify your email for Trace");
    expect(mail!.text).toContain(`${ORIGIN}/api/auth/verify-email?token=`);
    expect(mail!.text).toContain("callbackURL=%2Fverify-email");
    expect(await verified("new@example.com")).toBe(0);
  });

  it("verifies the email from the link without signing anyone in, and lands on /verify-email", async () => {
    await signUp("click@example.com");
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    const link = sent[0]!.text.match(/https?:\/\/\S+/)![0];
    const res = await request("GET", link);
    expect(res.status).toBe(302);
    expect(res.headers.get("location")).toBe("/verify-email");
    expect(res.headers.getSetCookie().join(";")).not.toContain("session_token");
    expect(await verified("click@example.com")).toBe(1);
  });

  it("sends a bad link to /verify-email with an error", async () => {
    const res = await request("GET", `${ORIGIN}/api/auth/verify-email?token=not-a-jwt&callbackURL=%2Fverify-email`);
    expect(res.status).toBe(302);
    expect(res.headers.get("location")).toBe("/verify-email?error=INVALID_TOKEN");
  });

  it("resends for a signed-in, unverified person; refuses once verified", async () => {
    const cookie = await signUp("resend@example.com");
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    // Within a minute of the sign-up mail: the same answer, nothing sent.
    const early = await post("/send-verification-email", { email: "resend@example.com" }, cookie);
    expect(early.status).toBe(200);
    await settle();
    expect(sent).toHaveLength(1);
    await passGap();
    const res = await post("/send-verification-email", { email: "resend@example.com" }, cookie);
    expect(res.status).toBe(200);
    await vi.waitFor(() => expect(sent).toHaveLength(2));

    await DB.prepare("update user set email_verified = 1 where email = 'resend@example.com'").run();
    const fresh = cookieOf(await post("/sign-in/email", { email: "resend@example.com", password: PASSWORD }));
    const again = await post("/send-verification-email", { email: "resend@example.com" }, fresh);
    expect(again.status).toBe(400);
    // The Android app hides its banner on this answer: keep it stable.
    expect(await again.json()).toEqual({ code: "EMAIL_ALREADY_VERIFIED", message: "Email is already verified" });
  });

  it("limits verification requests: 3 per 15 minutes per address", async () => {
    const statuses: number[] = [];
    for (let i = 0; i < 5; i++) statuses.push((await post("/send-verification-email", { email: "nobody@example.com" }, "", "198.51.100.20")).status);
    expect(statuses).toEqual([200, 200, 200, 429, 429]);
  });
});

describe("password reset", () => {
  it("sends one reset email to a known address, linking to the web page", async () => {
    await signUp("reset@example.com");
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    sent.length = 0;
    const res = await post("/request-password-reset", { email: "reset@example.com" });
    expect(res.status).toBe(200);
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    expect(sent[0]!.to).toBe("reset@example.com");
    expect(sent[0]!.subject).toBe("Reset your Trace password");
    expect(sent[0]!.text).toContain(`${ORIGIN}/reset-password?token=`);
  });

  it("answers an unknown address exactly the same and sends nothing", async () => {
    await signUp("known@example.com");
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    sent.length = 0;
    const known = await post("/request-password-reset", { email: "known@example.com" });
    const unknown = await post("/request-password-reset", { email: "unknown@example.com" });
    expect(unknown.status).toBe(known.status);
    expect(await unknown.json()).toEqual(await known.json());
    await settle();
    expect(sent.map((m) => m.to)).toEqual(["known@example.com"]);
  });

  it("sets the new password with the token, ends every session, and the token works only once", async () => {
    const cookie = await signUp("change@example.com");
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    sent.length = 0;
    await post("/request-password-reset", { email: "change@example.com" });
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    const token = tokenIn(sent[0]!);

    const res = await post("/reset-password", { token, newPassword: "a-brand-new-password" });
    expect(res.status).toBe(200);
    // The old session is gone (revokeSessionsOnPasswordReset).
    const { id } = (await DB.prepare("select id from user where email = 'change@example.com'").first<{ id: string }>())!;
    expect((await DB.prepare("select count(*) n from session where user_id = ?").bind(id).first<{ n: number }>())!.n).toBe(0);
    // The signed cookie cache may still answer for up to 5 minutes (ADR 0014); the database no longer knows the session.
    expect(await (await request("GET", "/get-session?disableCookieCache=true", undefined, cookie)).json()).toBeNull();
    // The new password works, the old one doesn't.
    expect((await post("/sign-in/email", { email: "change@example.com", password: "a-brand-new-password" })).status).toBe(200);
    expect((await post("/sign-in/email", { email: "change@example.com", password: PASSWORD })).status).toBe(401);
    // Used once.
    const again = await post("/reset-password", { token, newPassword: "another-new-password" });
    expect(again.status).toBe(400);
    expect(((await again.json()) as { code: string }).code).toBe("INVALID_TOKEN");
  });

  it("refuses an invalid token and a too-short password", async () => {
    const bad = await post("/reset-password", { token: "not-a-real-token", newPassword: "long-enough-password" });
    expect(bad.status).toBe(400);
    expect(((await bad.json()) as { code: string }).code).toBe("INVALID_TOKEN");
    const short = await post("/reset-password", { token: "not-a-real-token", newPassword: "short" });
    expect(short.status).toBe(400);
    expect(((await short.json()) as { code: string }).code).toBe("PASSWORD_TOO_SHORT");
  });

  it("refuses an address that isn't an email", async () => {
    const res = await post("/request-password-reset", { email: "not-an-email" });
    expect(res.status).toBe(400);
    expect(((await res.json()) as { code: string }).code).toBe("VALIDATION_ERROR");
  });

  it("limits reset requests: 3 per 15 minutes per address", async () => {
    const statuses: number[] = [];
    for (let i = 0; i < 5; i++) statuses.push((await post("/request-password-reset", { email: "nobody@example.com" }, "", "198.51.100.30")).status);
    expect(statuses).toEqual([200, 200, 200, 429, 429]);
  });

  it("sends one reset a minute per person, even across addresses, and answers the same", async () => {
    await signUp("gap@example.com");
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    sent.length = 0;
    const first = await post("/request-password-reset", { email: "gap@example.com" });
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    const second = await post("/request-password-reset", { email: "gap@example.com" });
    expect(second.status).toBe(first.status);
    expect(await second.json()).toEqual(await first.json());
    await settle();
    expect(sent).toHaveLength(1);
    await passGap();
    expect((await post("/request-password-reset", { email: "gap@example.com" })).status).toBe(200);
    await vi.waitFor(() => expect(sent).toHaveLength(2));
  });

  it("caps reset mail per person even across addresses: 3 per 15 minutes", async () => {
    await signUp("flood@example.com");
    await vi.waitFor(() => expect(sent).toHaveLength(1));
    sent.length = 0;
    for (let i = 0; i < 5; i++) {
      expect((await post("/request-password-reset", { email: "flood@example.com" })).status).toBe(200);
      await settle();
      await passGap();
    }
    await vi.waitFor(() => expect(sent).toHaveLength(3));
    await settle();
    expect(sent).toHaveLength(3);
  });
});

describe("sign-up limits and names", () => {
  it("limits sign-ups: 5 an hour per IP", async () => {
    const statuses: number[] = [];
    for (let i = 0; i < 7; i++) {
      statuses.push((await post("/sign-up/email", { name: "Many", email: `many${i}@example.com`, password: PASSWORD }, "", "198.51.100.40")).status);
    }
    expect(statuses).toEqual([200, 200, 200, 200, 200, 429, 429]);
  });

  it("keeps the 1-hour sign-up count when Better Auth prunes rows older than its longest window", async () => {
    // Better Auth deletes rows whose last request is older than its longest rule window: now 1 hour, so a sign-up
    // count from 20 minutes ago stays (with the old 15-minute longest window it would have gone).
    const ago = Date.now() - 20 * 60 * 1000;
    await DB.prepare("insert into rate_limit (id, key, count, last_request) values ('ip-old', '198.51.100.41|/sign-up/email', 5, ?)").bind(ago).run();
    await DB.prepare("insert into rate_limit (id, key, count, last_request) values ('ip-ancient', '198.51.100.43|/sign-up/email', 5, ?)").bind(Date.now() - 2 * 60 * 60 * 1000).run();
    // A 15-minute rule whose window has passed makes Better Auth prune.
    await DB.prepare("insert into rate_limit (id, key, count, last_request) values ('ip-reset', '198.51.100.42|/request-password-reset', 3, ?)").bind(Date.now() - 16 * 60 * 1000).run();
    expect((await post("/request-password-reset", { email: "nobody@example.com" }, "", "198.51.100.42")).status).toBe(200);
    await settle();
    // The prune ran: a row older than an hour is gone.
    expect(await DB.prepare("select 1 from rate_limit where id = 'ip-ancient'").first()).toBeNull();
    const res = await post("/sign-up/email", { name: "Late", email: "late@example.com", password: PASSWORD }, "", "198.51.100.41");
    expect(res.status).toBe(429);
  });

  it("refuses a name over 100 characters: 400 VALIDATION_ERROR on name, no account made", async () => {
    const res = await post("/sign-up/email", { name: "n".repeat(101), email: "longname@example.com", password: PASSWORD });
    expect(res.status).toBe(400);
    expect(await res.json()).toEqual({ code: "VALIDATION_ERROR", message: expect.any(String), issues: [{ path: "name", message: "Keep it under 100 characters." }] });
    expect(await DB.prepare("select 1 from user where email = 'longname@example.com'").first()).toBeNull();
  });

  it("refuses a name over 100 characters on a profile edit", async () => {
    const cookie = await signUp("rename@example.com");
    const res = await post("/update-user", { name: "n".repeat(101) }, cookie);
    expect(res.status).toBe(400);
    expect(((await res.json()) as { issues: { path: string }[] }).issues).toEqual([{ path: "name", message: "Keep it under 100 characters." }]);
    expect((await post("/update-user", { name: "  Short name  " }, cookie)).status).toBe(200);
    expect((await DB.prepare("select name from user where email = 'rename@example.com'").first<{ name: string }>())?.name).toBe("Short name");
  });

  it("stores a sign-up name trimmed, so 100 characters with spaces around fit", async () => {
    const name = "n".repeat(100);
    expect((await post("/sign-up/email", { name: `  ${name}  `, email: "trimmed@example.com", password: PASSWORD })).status).toBe(200);
    expect((await DB.prepare("select name from user where email = 'trimmed@example.com'").first<{ name: string }>())?.name).toBe(name);
    await vi.waitFor(() => expect(sent.map((m) => m.to)).toContain("trimmed@example.com"));
  });
});

describe("mail day cap", () => {
  const today = () => new Date().toISOString().slice(0, 10);
  const setDay = (count: number) =>
    DB.prepare("insert into rate_limit (id, key, count, last_request) values (?1, ?1, ?2, ?3) on conflict(key) do update set count = ?2")
      .bind(`mail:day:${today()}`, count, Date.parse(`${today()}T00:00:00Z`) + 86_400_000)
      .run();

  it("stops verify mails at 300 for the day but still sends password resets", async () => {
    await setDay(300);
    await signUp("capped@example.com");
    await settle();
    expect(sent).toEqual([]);
    expect((await post("/request-password-reset", { email: "capped@example.com" })).status).toBe(200);
    await vi.waitFor(() => expect(sent.map((m) => m.subject)).toEqual(["Reset your Trace password"]));
    const row = await DB.prepare("select count from rate_limit where key = ?").bind(`mail:day:${today()}`).first<{ count: number }>();
    expect(row?.count).toBe(301);
  });

  it("stops resets at 400", async () => {
    await signUp("capped2@example.com");
    await setDay(400);
    sent.length = 0;
    expect((await post("/request-password-reset", { email: "capped2@example.com" })).status).toBe(200);
    await settle();
    expect(sent).toEqual([]);
  });

  it("survives Better Auth's pruning for the whole day (its row is dated at the day's end)", async () => {
    await setDay(10);
    await DB.prepare("delete from rate_limit where last_request < ?").bind(Date.now() - 60 * 60 * 1000).run();
    const row = await DB.prepare("select count from rate_limit where key = ?").bind(`mail:day:${today()}`).first<{ count: number }>();
    expect(row?.count).toBe(10);
    await DB.prepare("delete from rate_limit where key = ?").bind(`mail:day:${today()}`).run();
  });
});

describe("migration 0016", () => {
  it("marks every account made before it as verified", async () => {
    const now = Date.now();
    await DB.prepare("insert into user (id, name, email, email_verified, created_at, updated_at) values ('old-1', 'Old', 'old@example.com', 0, ?, ?)")
      .bind(now, now)
      .run();
    const sql = readFileSync(join(DRIZZLE, "0016_existing_users_verified.sql"), "utf8");
    for (const part of sql.split("--> statement-breakpoint")) if (part.trim()) await DB.prepare(part).run();
    expect(await verified("old@example.com")).toBe(1);
  });
});
