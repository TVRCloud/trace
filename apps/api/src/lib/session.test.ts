import { describe, expect, it } from "vitest";
import { readCachedSession, secureAuthResponse } from "./session";

// Builds cookies the way Better Auth 1.7 does for its "compact" cookie cache
// (better-auth/dist/cookies: setCookieCache), so these tests break loudly if an
// upgrade changes the format.

const SECRET = "test-secret-at-least-32-characters-long";
const env = { BETTER_AUTH_SECRET: SECRET, BETTER_AUTH_URL: "http://localhost:5173" };
const TOKEN = "IP5p2134pSRCLjtANFKacbde7nCpgxmX";

const b64url = (bytes: Uint8Array) =>
  btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

async function hmac(secret: string, data: string) {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  return b64url(new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(data))));
}

async function cookies(opts: { expiresAt?: number; token?: string; secret?: string; prefix?: string } = {}) {
  const now = Date.now();
  const sessionData = {
    session: {
      id: "s1",
      userId: "u1",
      token: opts.token ?? TOKEN,
      expiresAt: new Date(now + 7 * 864e5).toISOString(),
      createdAt: new Date(now).toISOString(),
      updatedAt: new Date(now).toISOString(),
    },
    user: {
      id: "u1",
      email: "a@example.com",
      name: "A",
      emailVerified: false,
      createdAt: new Date(now).toISOString(),
      updatedAt: new Date(now).toISOString(),
    },
    updatedAt: now,
    version: "1",
  };
  const expiresAt = opts.expiresAt ?? now + 300_000;
  const signature = await hmac(opts.secret ?? SECRET, JSON.stringify({ ...sessionData, expiresAt }));
  const data = b64url(new TextEncoder().encode(JSON.stringify({ session: sessionData, expiresAt, signature })));
  const prefix = opts.prefix ?? "";
  return new Headers({
    cookie: `${prefix}better-auth.session_token=${encodeURIComponent(`${TOKEN}.sig`)}; ${prefix}better-auth.session_data=${data}`,
  });
}

describe("readCachedSession", () => {
  it("returns session and user from a valid cache", async () => {
    const result = await readCachedSession(await cookies(), env);
    expect(result?.user.id).toBe("u1");
    expect(result?.session.token).toBe(TOKEN);
  });

  it("rejects a cache signed with another secret", async () => {
    expect(await readCachedSession(await cookies({ secret: "x".repeat(40) }), env)).toBeNull();
  });

  it("rejects an expired cache", async () => {
    expect(await readCachedSession(await cookies({ expiresAt: Date.now() - 1 }), env)).toBeNull();
  });

  it("rejects a cache for a different session token", async () => {
    expect(await readCachedSession(await cookies({ token: "other" }), env)).toBeNull();
  });

  it("rejects a cache without the session token cookie", async () => {
    const headers = await cookies();
    headers.set("cookie", headers.get("cookie")!.split("; ")[1]!);
    expect(await readCachedSession(headers, env)).toBeNull();
  });

  it("reads __Secure- cookies when the base URL is https", async () => {
    const httpsEnv = { ...env, BETTER_AUTH_URL: "https://app.example.com" };
    expect(await readCachedSession(await cookies({ prefix: "__Secure-" }), httpsEnv)).not.toBeNull();
    expect(await readCachedSession(await cookies(), httpsEnv)).toBeNull();
  });
});

describe("secureAuthResponse", () => {
  const ok = () => new Response(JSON.stringify({ success: true }), { status: 200, headers: { "content-type": "application/json" } });
  it("tells the browser to clear its site data after sign-out and after account deletion", async () => {
    for (const path of ["/api/auth/sign-out", "/api/auth/delete-user"]) {
      expect((await secureAuthResponse(path, ok())).headers.get("clear-site-data")).toBe('"cookies", "storage"');
    }
  });
  it("does not clear anything for a failed deletion", async () => {
    const refused = new Response(JSON.stringify({ code: "ONLY_ADMIN", message: "no" }), { status: 403, headers: { "content-type": "application/json" } });
    expect((await secureAuthResponse("/api/auth/delete-user", refused)).headers.get("clear-site-data")).toBeNull();
  });
});
