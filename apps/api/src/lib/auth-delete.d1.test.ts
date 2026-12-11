/// <reference types="node" />
import { mkdtempSync, readFileSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { D1Database } from "@cloudflare/workers-types";
import { getPlatformProxy } from "wrangler";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import type { Bindings } from "../env";
import { createAuth } from "./auth";
import { secureAuthResponse } from "./session";

// POST /api/auth/delete-user through the real Better Auth instance on a real
// local D1 (issue #43): password required, the only admin refused, and a
// delete that removes the person. No server is started.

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
  env = { DB, BETTER_AUTH_SECRET: "test-secret-at-least-32-characters-long", BETTER_AUTH_URL: ORIGIN } as unknown as Bindings;
}, 60_000);

afterAll(async () => {
  await dispose?.();
  rmSync(dir, { recursive: true, force: true });
});

// A new address per call: sign-up and delete-user are rate limited per address.
let ip = 0;
const call = async (path: string, body: unknown, cookie = "", address?: string) => {
  const request = new Request(`${ORIGIN}/api/auth${path}`, {
    method: "POST",
    headers: { "content-type": "application/json", origin: ORIGIN, cookie, "cf-connecting-ip": address ?? `203.0.113.${(ip += 1)}` },
    body: JSON.stringify(body),
  });
  return secureAuthResponse(`/api/auth${path}`, await createAuth(env).handler(request));
};
const signUp = async (email: string) => {
  const res = await call("/sign-up/email", { name: "Test", email, password: PASSWORD });
  expect(res.status).toBe(200);
  return res.headers.getSetCookie().map((c) => c.split(";")[0]).join("; ");
};
const users = async (email: string) => (await DB.prepare("select count(*) n from user where email = ?").bind(email).first<{ n: number }>())!.n;

describe("POST /api/auth/delete-user", () => {
  it("refuses without a password, even with a fresh session", async () => {
    const cookie = await signUp("nopw@example.com");
    const res = await call("/delete-user", {}, cookie);
    expect(res.status).toBe(400);
    expect(((await res.json()) as { code: string }).code).toBe("PASSWORD_REQUIRED");
    expect(await users("nopw@example.com")).toBe(1);
  });

  it("refuses a wrong password", async () => {
    const cookie = await signUp("wrong@example.com");
    const res = await call("/delete-user", { password: "not-the-password" }, cookie);
    expect(res.status).toBe(400);
    expect(((await res.json()) as { code: string }).code).toBe("INVALID_PASSWORD");
    expect(await users("wrong@example.com")).toBe(1);
  });

  it("limits password guesses: 5 a minute per address", async () => {
    const cookie = await signUp("limit@example.com");
    const statuses: number[] = [];
    for (let i = 0; i < 7; i++) statuses.push((await call("/delete-user", { password: "nope-nope-nope" }, cookie, "198.51.100.7")).status);
    expect(statuses).toEqual([400, 400, 400, 400, 400, 429, 429]);
    expect(await users("limit@example.com")).toBe(1);
  });

  it("refuses when signed out", async () => {
    expect((await call("/delete-user", { password: PASSWORD })).status).toBe(401);
  });

  it("deletes the person, their data and their sessions with the right password", async () => {
    const cookie = await signUp("gone@example.com");
    const { id } = (await DB.prepare("select id from user where email = 'gone@example.com'").first<{ id: string }>())!;
    const now = Date.now();
    await DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values ('acc-gone', ?, 'Bank', 'bank', ?, ?)").bind(id, now, now).run();
    const res = await call("/delete-user", { password: PASSWORD }, cookie);
    expect(res.status).toBe(200);
    expect(res.headers.get("clear-site-data")).toBe('"cookies", "storage"');
    expect(await users("gone@example.com")).toBe(0);
    for (const t of ["accounts", "session", "account", "user_settings", "categories"]) {
      expect((await DB.prepare(`select count(*) n from ${t} where user_id = ?`).bind(id).first<{ n: number }>())!.n, t).toBe(0);
    }
  });

  it("also removes the rate_limit counters and verification rows that name the person, and nobody else's", async () => {
    const cookie = await signUp("traces@example.com");
    const { id } = (await DB.prepare("select id from user where email = 'traces@example.com'").first<{ id: string }>())!;
    const now = Date.now();
    const keys = [`api:write:${id}`, `api:sync:${id}`, `mail:reset:${id}`, `mail:verify:${id}`, `mail:reset:cooldown:${id}`, `mail:verify:cooldown:${id}`, "api:write:someone-else", "mail:day:2026-12-11"];
    await DB.batch([
      ...keys.map((k) => DB.prepare("insert into rate_limit (id, key, count, last_request) values (?1, ?1, 1, ?2)").bind(k, now)),
      DB.prepare("insert into verification (id, identifier, value, expires_at, created_at, updated_at) values ('v1', 'reset-password:tok', ?, ?, ?, ?)").bind(id, now + 1e6, now, now),
      DB.prepare("insert into verification (id, identifier, value, expires_at, created_at, updated_at) values ('v2', 'traces@example.com', 'x', ?, ?, ?)").bind(now + 1e6, now, now),
      DB.prepare("insert into verification (id, identifier, value, expires_at, created_at, updated_at) values ('v3', 'reset-password:other', 'other-user', ?, ?, ?)").bind(now + 1e6, now, now),
    ]);
    expect((await call("/delete-user", { password: PASSWORD }, cookie)).status).toBe(200);
    const left = (await DB.prepare(`select key from rate_limit where key in (${keys.map(() => "?").join(",")})`).bind(...keys).all<{ key: string }>()).results.map((r) => r.key);
    expect(left.sort()).toEqual(["api:write:someone-else", "mail:day:2026-12-11"]);
    const ids = (await DB.prepare("select id from verification where id in ('v1', 'v2', 'v3')").all<{ id: string }>()).results.map((r) => r.id);
    expect(ids).toEqual(["v3"]);
  });

  it("refuses the only admin, then lets an admin go once another exists", async () => {
    const first = await signUp("admin1@example.com");
    await DB.prepare("update user set role = 'admin' where email = 'admin1@example.com'").run();
    const refused = await call("/delete-user", { password: PASSWORD }, first);
    expect(refused.status).toBe(403);
    const body = (await refused.json()) as { code: string; message: string };
    expect(body.code).toBe("ONLY_ADMIN");
    expect(body.message).toContain("only admin");
    expect(await users("admin1@example.com")).toBe(1);

    await signUp("admin2@example.com");
    await DB.prepare("update user set role = 'admin' where email = 'admin2@example.com'").run();
    expect((await call("/delete-user", { password: PASSWORD }, first)).status).toBe(200);
    expect(await users("admin1@example.com")).toBe(0);
  });

  it("two admins deleting at the same moment: one goes, the other stays as the last admin", async () => {
    const a = await signUp("race-a@example.com");
    const b = await signUp("race-b@example.com");
    await DB.prepare("update user set role = 'user'").run();
    await DB.prepare("update user set role = 'admin' where email in ('race-a@example.com', 'race-b@example.com')").run();
    const statuses = (await Promise.all([a, b].map((cookie) => call("/delete-user", { password: PASSWORD }, cookie)))).map((r) => r.status);
    expect(statuses.sort()).toEqual([200, 403]);
    const admins = await DB.prepare("select count(*) n from user where role = 'admin'").first<{ n: number }>();
    expect(admins!.n).toBe(1);
  });
});
