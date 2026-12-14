import { adminAudit } from "@trace/db";
import { ADMIN_ANNOUNCEMENTS_PER_HOUR, ADMIN_WRITES_PER_MINUTE, type AdminPermission, type AuditAction, can, ErrorCode, isAdminRole } from "@trace/shared";
import { and, count, eq, gt } from "drizzle-orm";
import type { MiddlewareHandler } from "hono";
import { createDb } from "./db";
import { WRITE_LIMITS, countHit, retryAfterSeconds } from "./rate-limit";
import { apiError } from "./errors";
import type { AppEnv } from "./router";
import { getSession } from "./session";
import { log } from "./telemetry/log";
import { currentContext, setRequestSession } from "./telemetry/request-context";

// The admin guard chain (ADR 0021), every check on the server:
//   requireAdmin      every /api/admin/* route (deny by default): session and role from the database
//   requirePermission each route names the permission it needs
//   requireSameOrigin changes only from our web origin, as JSON (CSRF)
//   limitAdminWrites  at most ADMIN_WRITES_PER_MINUTE changes per admin

/** Admins are users whose database role grants admin permissions. */
export function isAdmin(user: object): boolean {
  return "role" in user && isAdminRole(user.role);
}

export const requireAdmin: MiddlewareHandler<AppEnv> = async (c, next) => {
  // Admin answers are never cached or indexed, whatever happens below.
  c.header("cache-control", "no-store");
  c.header("x-robots-tag", "noindex, nofollow");
  const refreshed = new Headers();
  const data = await getSession(c.req.raw.headers, c.env, { responseHeaders: refreshed, authoritative: true });
  for (const cookie of refreshed.getSetCookie()) c.header("set-cookie", cookie, { append: true });
  if (!data) return apiError(c, 401, ErrorCode.UNAUTHORIZED, "Please sign in.");
  if (!isAdmin(data.user)) {
    log("warn", "admin.denied", { path: c.req.path });
    return apiError(c, 403, ErrorCode.FORBIDDEN, "You don't have access to the admin area.");
  }
  setRequestSession(data.session.id, (data.user as { role?: unknown }).role);
  await next();
};

export function requirePermission(permission: AdminPermission): MiddlewareHandler<AppEnv> {
  return async (c, next) => {
    if (!can(currentContext()?.role, permission)) {
      log("warn", "admin.denied", { path: c.req.path, permission });
      return apiError(c, 403, ErrorCode.FORBIDDEN, "Your role can't do that.");
    }
    await next();
  };
}

/** The web app's origin: the only one allowed to make admin changes. */
export function appOrigin(betterAuthUrl: string): string {
  return new URL(betterAuthUrl).origin;
}

/**
 * True when [origin] is the web app's origin. Against a local API (a
 * BETTER_AUTH_URL on localhost) any localhost port counts, because Vite moves
 * to the next port when 5173 is busy; production accepts the one exact origin.
 */
export function isAppOrigin(origin: string | undefined, betterAuthUrl: string): boolean {
  if (!origin) return false;
  const expected = appOrigin(betterAuthUrl);
  if (origin === expected) return true;
  try {
    const want = new URL(expected);
    const got = new URL(origin);
    const local = (h: string) => h === "localhost" || h === "127.0.0.1";
    return want.protocol === "http:" && local(want.hostname) && got.protocol === "http:" && local(got.hostname);
  } catch {
    return false;
  }
}

export const requireSameOrigin: MiddlewareHandler<AppEnv> = async (c, next) => {
  const origin = c.req.header("origin");
  const json = c.req.header("content-type")?.startsWith("application/json");
  if (!isAppOrigin(origin, c.env.BETTER_AUTH_URL) || !json) {
    // The origin is public information (a browser header); it says which address the request came from.
    log("warn", "admin.bad_origin", { path: c.req.path, origin: origin ?? "none", expected: appOrigin(c.env.BETTER_AUTH_URL), json: !!json });
    return apiError(c, 403, ErrorCode.FORBIDDEN, "Admin changes can only be made from the Trace web app.");
  }
  await next();
};

export const limitAdminWrites: MiddlewareHandler<AppEnv> = async (c, next) => {
  const actorId = currentContext()?.userId;
  if (actorId) {
    const since = Date.now() - 60_000;
    const row = await createDb(c.env.DB)
      .select({ n: count() })
      .from(adminAudit)
      .where(and(eq(adminAudit.actorId, actorId), eq(adminAudit.action, "config.change"), gt(adminAudit.createdAt, since)))
      .get();
    if ((row?.n ?? 0) >= ADMIN_WRITES_PER_MINUTE) {
      c.header("retry-after", "60");
      return apiError(c, 429, ErrorCode.RATE_LIMITED, "Too many changes. Wait a minute and try again.");
    }
  }
  await next();
};

/** At most ADMIN_ANNOUNCEMENTS_PER_HOUR announcements per admin an hour (counted from the activity log). */
export const limitAnnouncements: MiddlewareHandler<AppEnv> = async (c, next) => {
  const actorId = currentContext()?.userId;
  if (actorId) {
    const since = Date.now() - 3_600_000;
    const row = await createDb(c.env.DB)
      .select({ n: count() })
      .from(adminAudit)
      .where(and(eq(adminAudit.actorId, actorId), eq(adminAudit.action, "announcement.send"), gt(adminAudit.createdAt, since)))
      .get();
    if ((row?.n ?? 0) >= ADMIN_ANNOUNCEMENTS_PER_HOUR) {
      c.header("retry-after", "3600");
      return apiError(c, 429, ErrorCode.RATE_LIMITED, "Too many announcements this hour. Try again later.");
    }
  }
  await next();
};

/**
 * At most WRITE_LIMITS.adminPreview (300) previews per admin an hour, counted in the rate_limit table (one upsert), not the activity log: a
 * preview writes no audit row. If the counter itself fails the preview goes through (it is a read).
 */
export const limitAdminPreview: MiddlewareHandler<AppEnv> = async (c, next) => {
  const actorId = currentContext()?.userId;
  if (actorId) {
    const { max, windowMs } = WRITE_LIMITS.adminPreview;
    const now = Date.now();
    const hit = await countHit(c.env.DB, `api:adminPreview:${actorId}`, windowMs, now).catch(() => undefined);
    if (hit && hit.count > max) {
      c.header("retry-after", String(retryAfterSeconds(hit.lastRequest, windowMs, now)));
      return apiError(c, 429, ErrorCode.RATE_LIMITED, "Too many previews. Try again in a while.");
    }
  }
  await next();
};

/** One row in the permanent activity log; values are stored as JSON. */
export async function recordAudit(
  env: AppEnv["Bindings"],
  entry: { action: AuditAction; actorId?: string; target?: string; before?: unknown; after?: unknown },
) {
  await createDb(env.DB)
    .insert(adminAudit)
    .values({
      action: entry.action,
      actorId: entry.actorId ?? currentContext()?.userId ?? null,
      target: entry.target ?? null,
      before: entry.before === undefined ? null : JSON.stringify(entry.before),
      after: entry.after === undefined ? null : JSON.stringify(entry.after),
      requestId: currentContext()?.requestId ?? null,
    });
}
