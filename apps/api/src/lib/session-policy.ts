import { getSessionCookie } from "better-auth/cookies";

// Session rules on top of Better Auth's defaults (ADR 0015, OWASP Session
// Management Cheat Sheet). Pure functions so they're testable without D1.

/** Idle timeout: a session unused for this long expires (Better Auth's sliding `expiresIn`). */
export const SESSION_IDLE_SECONDS = 7 * 24 * 60 * 60;

/** Absolute timeout: no session outlives this, however active. Better Auth has no option for it. */
export const SESSION_MAX_AGE_MS = 30 * 24 * 60 * 60 * 1000;

/** Sensitive actions need a sign-in this recent (Better Auth's `freshAge`). */
export const SESSION_FRESH_SECONDS = 24 * 60 * 60;

const toMs = (value: Date | string | number) => new Date(value).getTime();

/** True once a session is older than the absolute limit. */
export function isPastMaxAge(createdAt: Date | string | number, now = Date.now()): boolean {
  return now - toMs(createdAt) >= SESSION_MAX_AGE_MS;
}

/** The refreshed expiry, never later than createdAt + the absolute limit. */
export function capExpiresAt(createdAt: Date | string | number, proposed: Date): Date {
  const limit = toMs(createdAt) + SESSION_MAX_AGE_MS;
  return proposed.getTime() > limit ? new Date(limit) : proposed;
}

/** True when the session was created within the fresh window. */
export function isFresh(createdAt: Date | string | number, now = Date.now()): boolean {
  return now - toMs(createdAt) < SESSION_FRESH_SECONDS * 1000;
}

/** The unsigned session token from a request's cookies (`<token>.<signature>`), or null. */
export function sessionTokenFrom(headers: Headers | undefined): string | null {
  if (!headers) return null;
  const cookie = getSessionCookie(headers);
  return cookie ? (decodeURIComponent(cookie).split(".")[0] ?? null) : null;
}

/**
 * Auth responses that carry the session token in their JSON body (checked
 * against Better Auth 1.7.28's routes). The token belongs in the HttpOnly
 * cookie only; page scripts never need it (OWASP). Re-check on upgrades.
 */
export const TOKEN_BEARING_PATHS = new Set([
  "/api/auth/get-session",
  "/api/auth/sign-in/email",
  "/api/auth/sign-up/email",
  "/api/auth/change-password",
  "/api/auth/update-session",
  // Lists every session with its token; an injected script could call it
  // directly, so leaving it would defeat stripping the others.
  "/api/auth/list-sessions",
]);

/** Copy of an auth JSON body without `token` and `session.token` (also for each item of an array). */
export function withoutToken(body: unknown): unknown {
  if (Array.isArray(body)) return body.map(withoutToken);
  if (!body || typeof body !== "object") return body;
  const { token: _token, ...rest } = body as Record<string, unknown>;
  const session = rest.session;
  if (session && typeof session === "object") {
    const { token: _sessionToken, ...cleanSession } = session as Record<string, unknown>;
    rest.session = cleanSession;
  }
  return rest;
}

/**
 * Before-hook body change for /change-password: always revoke other sessions,
 * which also issues the current device a new token (OWASP: new session ID
 * after a privilege change). Better Auth only does it when the client asks.
 */
export function forceRevokeOtherSessions(path: string, body: unknown) {
  if (path !== "/change-password") return undefined;
  return { body: { ...(body as Record<string, unknown> | undefined), revokeOtherSessions: true } };
}
