import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import type { Bindings } from "../env";
import { startD1 } from "../test/d1-harness";
import { createAuth } from "./auth";
import { ITERATIONS, hashPassword, verifyPassword } from "./password";
import { upgradePasswordHash } from "./password-upgrade";

const ORIGIN = "http://localhost:5173";
const PASSWORD = "correct-horse-battery";

let dispose: () => Promise<void>;
let DB: D1Database;
let env: Bindings;

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  env = { DB, BETTER_AUTH_SECRET: "test-secret-at-least-32-characters-long", BETTER_AUTH_URL: ORIGIN } as unknown as Bindings;
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

const stored = async (email: string) =>
  (await DB.prepare("select a.user_id id, a.password from account a join user u on u.id = a.user_id where u.email = ?").bind(email).first<{ id: string; password: string }>())!;
const iterationsOf = (hash: string) => Number(hash.split("$")[1]);
const post = (path: string, body: unknown, address: string) =>
  createAuth(env).handler(
    new Request(`${ORIGIN}/api/auth${path}`, {
      method: "POST",
      headers: { "content-type": "application/json", origin: ORIGIN, "cf-connecting-ip": address },
      body: JSON.stringify(body),
    }),
  );

describe("password rehash on sign-in", () => {
  it("replaces an older hash after a successful sign-in, and the new one verifies", async () => {
    expect((await post("/sign-up/email", { name: "T", email: "old@example.com", password: PASSWORD }, "203.0.113.50")).status).toBe(200);
    const { id } = await stored("old@example.com");
    await DB.prepare("update account set password = ? where user_id = ?").bind(await hashPassword(PASSWORD, 1_000), id).run();

    expect((await post("/sign-in/email", { email: "old@example.com", password: "wrong-password-here" }, "203.0.113.51")).status).toBe(401);
    expect(iterationsOf((await stored("old@example.com")).password)).toBe(1_000);

    expect((await post("/sign-in/email", { email: "old@example.com", password: PASSWORD }, "203.0.113.52")).status).toBe(200);
    const after = (await stored("old@example.com")).password;
    expect(iterationsOf(after)).toBe(ITERATIONS);
    expect(await verifyPassword({ hash: after, password: PASSWORD })).toBe(true);
  });

  it("leaves a current hash alone and does not overwrite a hash that changed meanwhile", async () => {
    await post("/sign-up/email", { name: "T", email: "cur@example.com", password: PASSWORD }, "203.0.113.53");
    const { id, password } = await stored("cur@example.com");
    expect(await upgradePasswordHash(DB, id, PASSWORD)).toBe(false);
    expect((await stored("cur@example.com")).password).toBe(password);
  });
});
