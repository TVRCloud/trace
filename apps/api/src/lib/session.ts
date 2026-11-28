import { getCookieCache, getSessionCookie } from "better-auth/cookies";
import type { Context, MiddlewareHandler } from "hono";
import type { Bindings } from "../env";
import { createAuth } from "./auth";

// Fast session check (ADR 0014). Every signed-in request needs the session,
// and running Better Auth for it costs 6-15 ms CPU warm and 40-90 ms in a fresh
// isolate, over the free plan's 10 ms. Better Auth's cookie cache already holds
// the session and user, HMAC-signed with our secret, valid for 5 minutes.
// Verifying that signature is one WebCrypto call (well under 1 ms). Only when
// the cache is missing or expired do we fall back to Better Auth, which reads
// the database and sets a fresh cache cookie.

type CachedSession = NonNullable<Awaited<ReturnType<typeof getCookieCache>>>;
export type SessionData = { session: CachedSession["session"]; user: CachedSession["user"] };

/**
 * The session from the signed cookie cache, or null when it is missing,
 * tampered with, expired, or not bound to the current session token cookie.
 * Never touches the database.
 */
export async function readCachedSession(
  headers: Headers,
  env: Pick<Bindings, "BETTER_AUTH_SECRET" | "BETTER_AUTH_URL">,
): Promise<SessionData | null> {
  // The token cookie is `<token>.<signature>`. Requiring it (and matching the
  // cached token) means a signed-out browser, which loses both, never passes.
  const tokenCookie = getSessionCookie(headers);
  if (!tokenCookie) return null;

  const cached = await getCookieCache(headers, {
    secret: env.BETTER_AUTH_SECRET,
    // Better Auth uses __Secure- cookie names when its base URL is https.
    isSecure: env.BETTER_AUTH_URL.startsWith("https://"),
  });
  if (!cached) return null;

  const token = decodeURIComponent(tokenCookie).split(".")[0];
  if (cached.session.token !== token) return null;

  return { session: cached.session, user: cached.user };
}

/**
 * The current session: the cookie cache when valid, else Better Auth (database).
 * Set-Cookie headers from the fallback are copied onto `responseHeaders` so the
 * browser gets the refreshed cache.
 */
export async function getSession(
  headers: Headers,
  env: Bindings,
  responseHeaders?: Headers,
): Promise<SessionData | null> {
  const cached = await readCachedSession(headers, env);
  if (cached) return cached;

  const result = await createAuth(env).api.getSession({ headers, returnHeaders: true });
  if (responseHeaders) {
    for (const cookie of result.headers.getSetCookie()) responseHeaders.append("set-cookie", cookie);
  }
  return result.response as SessionData | null;
}

export type AuthVariables = { user: SessionData["user"]; session: SessionData["session"] };

/** Route middleware: 401 without a session, else sets c.var.user and c.var.session. */
export const requireAuth: MiddlewareHandler<{ Bindings: Bindings; Variables: AuthVariables }> = async (
  c,
  next,
) => {
  const refreshed = new Headers();
  const data = await getSession(c.req.raw.headers, c.env, refreshed);
  for (const cookie of refreshed.getSetCookie()) c.header("set-cookie", cookie, { append: true });
  if (!data) return c.json({ error: "unauthorized" }, 401);
  c.set("user", data.user);
  c.set("session", data.session);
  await next();
};

/**
 * GET /api/auth/get-session fast path: answers from the cookie cache with the
 * same JSON Better Auth returns. Falls through (returns null) when the cache
 * can't answer, or when the request has query options like disableCookieCache.
 */
export async function fastGetSession(c: Context<{ Bindings: Bindings }>) {
  if (new URL(c.req.url).search) return null;
  const cached = await readCachedSession(c.req.raw.headers, c.env);
  return cached ? c.json(cached) : null;
}
