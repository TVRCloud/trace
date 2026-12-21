import { getCookieCache } from "better-auth/cookies";
import type { Context, MiddlewareHandler } from "hono";
import type { Bindings } from "../env";
import { ErrorCode } from "@trace/shared";
import { createAuth } from "./auth";
import { apiError, normalizeAuthError } from "./errors";
import { setRequestUser } from "./telemetry/request-context";
import { TOKEN_BEARING_PATHS, isFresh, isPastMaxAge, sessionTokenFrom, withoutToken } from "./session-policy";

// Fast session check (ADR 0014). Every signed-in request needs the session,
// and running Better Auth for it costs 6-15 ms CPU warm and 40-90 ms in a fresh
// isolate, over the free plan's 10 ms. Better Auth's cookie cache already holds
// the session and user, HMAC-signed with our secret, valid for 5 minutes.
// Verifying that signature is one WebCrypto call (well under 1 ms). Only when
// the cache is missing or expired do we fall back to Better Auth, which reads
// the database and sets a fresh cache cookie. Session rules: ADR 0015.

type CachedSession = NonNullable<Awaited<ReturnType<typeof getCookieCache>>>;
export type SessionData = { session: CachedSession["session"]; user: CachedSession["user"] };

/**
 * The session from the signed cookie cache, or null when it is missing,
 * tampered with, expired, past the absolute limit, or not bound to the current
 * session token cookie. Never touches the database.
 */
export async function readCachedSession(
  headers: Headers,
  env: Pick<Bindings, "BETTER_AUTH_SECRET" | "BETTER_AUTH_URL">,
): Promise<SessionData | null> {
  // Requiring the token cookie (and matching the cached token) means a
  // signed-out browser, which loses both, never passes.
  const token = sessionTokenFrom(headers);
  if (!token) return null;

  const cached = await getCookieCache(headers, {
    secret: env.BETTER_AUTH_SECRET,
    // Better Auth uses __Secure- cookie names when its base URL is https.
    isSecure: env.BETTER_AUTH_URL.startsWith("https://"),
  });
  if (!cached || cached.session.token !== token) return null;
  if (isPastMaxAge(cached.session.createdAt)) return null;

  setRequestUser(cached.user.id);
  return { session: cached.session, user: cached.user };
}

/**
 * The current session: the cookie cache when valid, else Better Auth (database).
 * `authoritative` skips the cache, for sensitive actions that must see a
 * revocation immediately. Set-Cookie headers from Better Auth are copied onto
 * `responseHeaders` so the browser gets the refreshed cache.
 */
export async function getSession(
  headers: Headers,
  env: Bindings,
  options: { responseHeaders?: Headers; authoritative?: boolean } = {},
): Promise<SessionData | null> {
  if (!options.authoritative) {
    const cached = await readCachedSession(headers, env);
    if (cached) return cached;
  }

  const result = await createAuth(env).api.getSession({
    headers,
    returnHeaders: true,
    query: options.authoritative ? { disableCookieCache: true } : undefined,
  });
  for (const cookie of result.headers.getSetCookie()) options.responseHeaders?.append("set-cookie", cookie);
  const data = result.response as SessionData | null;
  // The databaseHook caps expiry at 30 days; this also covers any session
  // whose expiry was set before the cap existed.
  if (!data || isPastMaxAge(data.session.createdAt)) return null;
  setRequestUser(data.user.id);
  return data;
}

export type AuthVariables = { user: SessionData["user"]; session: SessionData["session"] };
type AuthEnv = { Bindings: Bindings; Variables: AuthVariables };

/**
 * Route middleware: 401 without a session, else sets c.var.user and c.var.session.
 * `fresh: true` is for sensitive actions (export, delete data): it checks the
 * database instead of the cache and needs a sign-in within the last day
 * (403 SESSION_NOT_FRESH otherwise; the client asks the user to sign in again).
 */
export function requireAuth(options: { fresh?: boolean } = {}): MiddlewareHandler<AuthEnv> {
  const handler: MiddlewareHandler<AuthEnv> = async (c, next) => {
    const refreshed = new Headers();
    const data = await getSession(c.req.raw.headers, c.env, {
      responseHeaders: refreshed,
      authoritative: options.fresh,
    });
    for (const cookie of refreshed.getSetCookie()) c.header("set-cookie", cookie, { append: true });
    if (!data) return apiError(c, 401, ErrorCode.UNAUTHORIZED, "Please sign in.");
    if (options.fresh && !isFresh(data.session.createdAt)) {
      return apiError(c, 403, ErrorCode.SESSION_NOT_FRESH, "Please sign in again to continue.");
    }
    c.set("user", data.user);
    c.set("session", data.session);
    await next();
  };
  // Named so write-safety.test.ts can check that the idempotency middleware is mounted after it.
  Object.defineProperty(handler, "name", { value: "requireAuth" });
  return handler;
}

/**
 * GET /api/auth/get-session fast path: answers from the cookie cache with the
 * JSON Better Auth returns (minus the token). Returns null when the cache
 * can't answer, or when the request has query options like disableCookieCache.
 */
export async function fastGetSession(c: Context<{ Bindings: Bindings }>) {
  if (new URL(c.req.url).search) return null;
  const cached = await readCachedSession(c.req.raw.headers, c.env);
  return cached ? c.json(withoutToken(cached)) : null;
}

/**
 * Hardens a Better Auth response before it leaves the Worker:
 * - errors get the shared shape (ADR 0016);
 * - removes the session token from JSON bodies (it lives in the HttpOnly cookie only);
 * - on sign-out and account deletion, tells the browser to clear cookies and stored data for the site.
 */
export async function secureAuthResponse(path: string, response: Response): Promise<Response> {
  if (response.status >= 400) return normalizeAuthError(response);
  const isSignOut = (path === "/api/auth/sign-out" || path === "/api/auth/delete-user") && response.ok;
  const stripToken =
    TOKEN_BEARING_PATHS.has(path) && response.headers.get("content-type")?.includes("application/json");
  if (!isSignOut && !stripToken) return response;

  const headers = new Headers(response.headers);
  let body: BodyInit | null = response.body;
  if (stripToken) {
    body = JSON.stringify(withoutToken(await response.json()));
    headers.delete("content-length");
  }
  // Not "cache": that would force every app file to download again.
  if (isSignOut) headers.set("clear-site-data", '"cookies", "storage"');
  return new Response(body, { status: response.status, statusText: response.statusText, headers });
}
