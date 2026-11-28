import { ErrorCode } from "@trace/shared";
import type { MiddlewareHandler } from "hono";
import { apiError } from "./errors";
import type { AppEnv } from "./router";
import { getSession } from "./session";
import { log } from "./telemetry/log";

/**
 * Admins are users whose `role` is "admin" in the database (ADR 0020). The
 * role is set only with `pnpm --filter @trace/api admin:grant`; no API call
 * can change it.
 */
export function isAdmin(user: object): boolean {
  return "role" in user && user.role === "admin";
}

/**
 * Route middleware for /admin/*: 401 without a session, 403 for a signed-in
 * non-admin (logged as admin.denied), else continues. Reads session and role
 * from the database, not the cookie cache, so a revoked session or a removed
 * role loses access at once.
 */
export const requireAdmin: MiddlewareHandler<AppEnv> = async (c, next) => {
  const refreshed = new Headers();
  const data = await getSession(c.req.raw.headers, c.env, { responseHeaders: refreshed, authoritative: true });
  for (const cookie of refreshed.getSetCookie()) c.header("set-cookie", cookie, { append: true });
  if (!data) return apiError(c, 401, ErrorCode.UNAUTHORIZED, "Please sign in.");
  if (!isAdmin(data.user)) {
    log("warn", "admin.denied", { path: c.req.routePath });
    return apiError(c, 403, ErrorCode.FORBIDDEN, "Only admins can change app controls.");
  }
  await next();
};
