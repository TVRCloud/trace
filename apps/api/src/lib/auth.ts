import * as schema from "@trace/db";
import { newId } from "@trace/shared";
import { betterAuth } from "better-auth";
import { drizzleAdapter } from "better-auth/adapters/drizzle";
import { createDb } from "./db";
import type { Bindings } from "../env";
import { hashPassword, verifyPassword } from "./password";

function buildAuth(env: Bindings) {
  return betterAuth({
    secret: env.BETTER_AUTH_SECRET,
    // Browsers use the `app` origin, which forwards /api here (ADR 0011), so baseURL is that origin.
    baseURL: env.BETTER_AUTH_URL,
    basePath: "/api/auth",
    database: drizzleAdapter(createDb(env.DB), { provider: "sqlite", schema }),
    emailAndPassword: {
      enabled: true,
      minPasswordLength: 10,
      maxPasswordLength: 128,
      // PBKDF2 via WebCrypto fits the Workers Free CPU limit; scrypt doesn't (ADR 0009).
      password: { hash: (password) => hashPassword(password), verify: verifyPassword },
    },
    // Signed session cookie, re-checked against D1 at most every 5 minutes,
    // so most requests skip the session lookup (old app did one per request).
    session: { cookieCache: { enabled: true, maxAge: 5 * 60 } },
    // The auth object is built per request (D1 is only bound inside a request),
    // so in-memory rate limits would reset every time. Keep them in D1.
    rateLimit: { enabled: true, storage: "database" },
    advanced: {
      database: { generateId: () => newId() },
      ipAddress: { ipAddressHeaders: ["cf-connecting-ip"] },
    },
  });
}

// Building Better Auth costs about 10 ms of CPU (measured on production), which
// is the whole Workers Free budget. Build it once per isolate and reuse it:
// `env` is the same object for every request an isolate serves, and the D1
// binding inside it is safe to share across requests.
let cached: { env: Bindings; auth: ReturnType<typeof buildAuth> } | undefined;

export function createAuth(env: Bindings) {
  if (cached?.env !== env) cached = { env, auth: buildAuth(env) };
  return cached.auth;
}
