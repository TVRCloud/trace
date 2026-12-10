import { ErrorCode } from "@trace/shared";
import type { MiddlewareHandler } from "hono";
import { apiError } from "./errors";
import type { AppEnv } from "./router";

/**
 * Hardening for every JSON response: the browser never sniffs it as another
 * type, and no cache keeps a person's money data. A route that chose its own
 * caching (public config, app update check) keeps it.
 */
export const apiHeaders: MiddlewareHandler<AppEnv> = async (c, next) => {
  await next();
  if (!c.res.headers.get("content-type")?.includes("application/json")) return;
  c.header("x-content-type-options", "nosniff");
  if (!c.res.headers.has("cache-control")) c.header("cache-control", "no-store");
};

/** Local development: the API's own origin setting points at localhost. Production never does. */
export function isLocal(env: AppEnv["Bindings"]): boolean {
  try {
    const url = new URL(env.BETTER_AUTH_URL);
    return url.protocol === "http:" && (url.hostname === "localhost" || url.hostname === "127.0.0.1");
  } catch {
    return false;
  }
}

/** The OpenAPI document maps every route: served only on a local API, a plain 404 in production. */
export const localOnly: MiddlewareHandler<AppEnv> = async (c, next) => {
  if (!isLocal(c.env)) return apiError(c, 404, ErrorCode.NOT_FOUND, "No such endpoint.");
  await next();
};
