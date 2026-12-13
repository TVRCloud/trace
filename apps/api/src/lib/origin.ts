import { ErrorCode } from "@trace/shared";
import type { MiddlewareHandler } from "hono";
import { appOrigin, isAppOrigin } from "./admin";
import { apiError } from "./errors";
import type { AppEnv } from "./router";
import { log } from "./telemetry/log";

/**
 * CSRF guard for signed-in writes. Browsers always send Origin on
 * POST/PATCH/PUT/DELETE, so a write from another site is refused. The mobile
 * app sends no Origin (it isn't a browser) and passes. Writes must be JSON,
 * which a plain HTML form can't send. Browsers also send Sec-Fetch-Site, which
 * a page can't forge: "cross-site" is refused even when Origin looks right;
 * same-origin, same-site, none (typed or bookmarked) and a missing header
 * (the app, older browsers) pass.
 */
export const rejectCrossOrigin: MiddlewareHandler<AppEnv> = async (c, next) => {
  if (c.req.method === "GET" || c.req.method === "HEAD") return next();
  const origin = c.req.header("origin");
  const fetchSite = c.req.header("sec-fetch-site");
  const hasBody = c.req.method !== "DELETE";
  const json = c.req.header("content-type")?.startsWith("application/json");
  if (fetchSite === "cross-site" || (origin && !isAppOrigin(origin, c.env.BETTER_AUTH_URL)) || (hasBody && !json)) {
    log("warn", "http.bad_origin", { path: c.req.path, origin: origin ?? "none", expected: appOrigin(c.env.BETTER_AUTH_URL), json: !!json, fetchSite: fetchSite ?? "none" });
    return apiError(c, 403, ErrorCode.FORBIDDEN, "Changes can only be made from the Trace apps.");
  }
  await next();
};
