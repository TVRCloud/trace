import * as schema from "@trace/db";
import { ErrorCode, newId } from "@trace/shared";
import { expo } from "@better-auth/expo";
import { betterAuth } from "better-auth";
import { drizzleAdapter } from "better-auth/adapters/drizzle";
import { APIError, createAuthMiddleware } from "better-auth/api";
import { isAdminRole } from "@trace/shared/admin";
import { eq } from "drizzle-orm";
import { DELETE_ACCOUNT_ERROR, deleteRequestProblem, forgetUser, stepDownAdmin } from "./account-deletion";
import { createDb } from "./db";
import { emailCheck } from "./email-check";
import { queueMail } from "./mail/deliver";
import {
  RESET_LINK_SECONDS,
  VERIFY_LINK_SECONDS,
  resetPasswordEmail,
  resetPasswordLink,
  verifyEmailEmail,
  verifyEmailLink,
} from "./mail/templates";
import { log } from "./telemetry/log";
import { setRequestUser } from "./telemetry/request-context";
import { checkName } from "./user-name";
import { ensureUserSetup } from "./user-setup";
import type { Bindings } from "../env";
import { hashPassword, verifyPassword } from "./password";
import { upgradePasswordHash } from "./password-upgrade";
import {
  SESSION_FRESH_SECONDS,
  SESSION_IDLE_SECONDS,
  capExpiresAt,
  forceRevokeOtherSessions,
  sessionTokenFrom,
} from "./session-policy";

/**
 * Per-address limits on top of Better Auth's defaults, stored in D1.
 * - delete-user: re-authentication guess protection (the password is checked there).
 * - sign-up/email: each sign-up sends a verification email (ADR 0034); 5 an hour per IP
 *   (Better Auth's default is 3 per 10 seconds).
 * - request-password-reset, send-verification-email: each sends an email, and Gmail
 *   allows about 500 a day (ADR 0034). lib/mail/deliver.ts also keeps a 1-minute gap
 *   between mails per person and kind, caps mail per person, and for all of Trace per day.
 * Better Auth deletes rate_limit rows older than its longest rule window (here 1 hour),
 * so every window here and in lib/rate-limit.ts fits inside it; the mail day counter
 * keeps its row by dating it at the end of its day (takeDailySlot).
 */
export const AUTH_RATE_RULES = {
  "/delete-user": { window: 60, max: 5 },
  "/sign-up/email": { window: 60 * 60, max: 5 },
  "/request-password-reset": { window: 15 * 60, max: 3 },
  "/send-verification-email": { window: 15 * 60, max: 3 },
};

function buildAuth(env: Bindings) {
  const db = createDb(env.DB);
  return betterAuth({
    secret: env.BETTER_AUTH_SECRET,
    // Browsers use the `app` origin, which forwards /api here (ADR 0011), so baseURL is that origin.
    baseURL: env.BETTER_AUTH_URL,
    basePath: "/api/auth",
    // The Android app (scheme trace://) signs in through Better Auth's Expo
    // plugin, which sends its origin in an expo-origin header. Expo Go uses
    // exp://<computer>:8081 origins: trusted only against a local API.
    plugins: [expo(), emailCheck()],
    trustedOrigins: env.BETTER_AUTH_URL.startsWith("http://localhost")
      ? ["trace://", "exp://", "exp://**"]
      : ["trace://"],
    database: drizzleAdapter(db, { provider: "sqlite", schema }),
    // The role lives on the user (ADR 0020). input: false: no client can set
    // it through sign-up or update-user; only the database (admin:grant) can.
    user: {
      additionalFields: { role: { type: "string", defaultValue: "user", input: false } },
      // Immediate, permanent delete (issue #43, ADR 0031). Every table that holds
      // a person's data has user_id ON DELETE CASCADE, so removing the user row
      // removes it all (account-deletion.d1.test.ts proves it on a real D1).
      deleteUser: {
        enabled: true,
        beforeDelete: async (user) => {
          // Read the role from the database, not from the session copy.
          const row = await db.select({ role: schema.user.role }).from(schema.user).where(eq(schema.user.id, user.id)).get();
          if (!isAdminRole(row?.role)) return;
          // An admin steps down first, in one statement that only matches while another admin exists. D1 runs one
          // statement at a time, so two admins deleting at once cannot both pass: the second finds no other admin.
          // (A delete that then fails leaves the person as a normal user; an admin can grant the role again.)
          if (!(await stepDownAdmin(env.DB, user.id))) throw new APIError("FORBIDDEN", DELETE_ACCOUNT_ERROR.ONLY_ADMIN);
        },
        afterDelete: async (user) => {
          // The account is already gone; leftovers here are only counters and expired-soon tokens, so a fault is logged.
          await forgetUser(env.DB, user).catch((error: unknown) =>
            log("warn", "auth.delete_cleanup_failed", { error: error instanceof Error ? error.name : "unknown" }),
          );
        },
      },
    },
    emailAndPassword: {
      enabled: true,
      minPasswordLength: 10,
      maxPasswordLength: 128,
      // PBKDF2 via WebCrypto fits the Workers Free CPU limit; scrypt doesn't (ADR 0009).
      password: { hash: (password) => hashPassword(password), verify: verifyPassword },
      // OWASP: a password reset ends every existing session.
      revokeSessionsOnPasswordReset: true,
      // ADR 0034. The link opens the web page (not Better Auth's redirect route), which posts the token back.
      // Unknown emails get the same answer and nothing is sent (Better Auth); mail goes out after the response.
      resetPasswordTokenExpiresIn: RESET_LINK_SECONDS,
      sendResetPassword: async ({ user, token }) =>
        queueMail(env, "reset", user, resetPasswordEmail(resetPasswordLink(env.BETTER_AUTH_URL, token), user.email)),
      // Soft verification: an unverified email never blocks sign-in (owner's choice, ADR 0034).
      requireEmailVerification: false,
    },
    emailVerification: {
      sendOnSignUp: true,
      // Never sign in from the link: someone could sign up with another person's address and their own password, and the
      // address owner clicking the link would land in that account (login CSRF). The link only marks the email verified.
      autoSignInAfterVerification: false,
      expiresIn: VERIFY_LINK_SECONDS,
      sendVerificationEmail: async ({ user, token }) =>
        queueMail(env, "verify", user, verifyEmailEmail(verifyEmailLink(env.BETTER_AUTH_URL, token), user.email)),
    },
    session: {
      // Sliding 7-day idle timeout; the 30-day absolute cap is the databaseHook below (ADR 0015).
      expiresIn: SESSION_IDLE_SECONDS,
      freshAge: SESSION_FRESH_SECONDS,
      // Signed session cookie, re-checked against D1 at most every 5 minutes;
      // lib/session.ts verifies it without running Better Auth (ADR 0014).
      cookieCache: { enabled: true, maxAge: 5 * 60 },
    },
    hooks: {
      before: createAuthMiddleware(async (ctx) => {
        // Deleting an account always needs the password (fresh re-authentication).
        if (deleteRequestProblem(ctx.path, ctx.body)) throw new APIError("BAD_REQUEST", DELETE_ACCOUNT_ERROR.PASSWORD_REQUIRED);
        // Names are stored trimmed; an oversized one is refused (400 VALIDATION_ERROR, issue on `name`).
        const name = checkName(ctx.path, ctx.body);
        if (name && "problem" in name) throw new APIError("BAD_REQUEST", { code: ErrorCode.VALIDATION_ERROR, message: name.problem });
        if (name) return { context: { ...ctx, body: name.body } };
        const forced = forceRevokeOtherSessions(ctx.path, ctx.body);
        if (forced) return { context: { ...ctx, ...forced } };
      }),
      // Ties the audit line to the account: the new session on sign-in or
      // sign-up, the existing one on sign-out and password changes.
      after: createAuthMiddleware(async (ctx) => {
        setRequestUser(ctx.context.newSession?.user.id ?? ctx.context.session?.user.id);
        // A password that checked out against an older, cheaper hash is stored again at today's cost (ADR 0009).
        const signedIn = ctx.path === "/sign-in/email" ? ctx.context.newSession?.user.id : undefined;
        const password = (ctx.body as { password?: unknown } | undefined)?.password;
        if (signedIn && typeof password === "string") {
          await upgradePasswordHash(env.DB, signedIn, password).catch((error: unknown) =>
            log("warn", "auth.rehash_failed", { error: error instanceof Error ? error.name : "unknown" }),
          );
        }
      }),
    },
    databaseHooks: {
      // Settings and default categories for every new person (issues #17, #19).
      user: { create: { after: async (user) => ensureUserSetup(env.DB, user.id) } },
      session: {
        update: {
          // A refresh never pushes expiry past createdAt + 30 days (absolute
          // timeout). Refreshes happen at most daily per session, so the extra
          // row read is rare.
          before: async (data, ctx) => {
            if (!(data.expiresAt instanceof Date)) return;
            const token = sessionTokenFrom(ctx?.headers ?? ctx?.request?.headers);
            if (!token) return;
            const row = await db
              .select({ createdAt: schema.session.createdAt })
              .from(schema.session)
              .where(eq(schema.session.token, token))
              .get();
            if (!row) return;
            return { data: { ...data, expiresAt: capExpiresAt(row.createdAt, data.expiresAt) } };
          },
        },
      },
    },
    // The auth object is built per request (D1 is only bound inside a request),
    // so in-memory rate limits would reset every time. Keep them in D1.
    rateLimit: {
      enabled: true,
      storage: "database",
      customRules: AUTH_RATE_RULES,
    },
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
