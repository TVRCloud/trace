import * as schema from "@trace/db";
import { newId } from "@trace/shared";
import { betterAuth } from "better-auth";
import { drizzleAdapter } from "better-auth/adapters/drizzle";
import { createDb } from "./db";
import type { Bindings } from "./env";

export function createAuth(env: Bindings) {
  return betterAuth({
    secret: env.BETTER_AUTH_SECRET,
    baseURL: env.BETTER_AUTH_URL,
    trustedOrigins: [env.WEB_ORIGIN],
    database: drizzleAdapter(createDb(env.DB), { provider: "sqlite", schema }),
    emailAndPassword: { enabled: true },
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
