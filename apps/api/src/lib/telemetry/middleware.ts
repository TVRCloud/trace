import { CLIENT_HEADER, parseClient, REQUEST_ID_HEADER } from "@trace/shared/telemetry";
import type { MiddlewareHandler } from "hono";
import type { AppEnv } from "../router";
import { log } from "./log";
import { currentContext, runWithContext } from "./request-context";

/**
 * First middleware on every request: gives it an id (Cloudflare's ray id
 * when present), reads the client header, runs the rest inside the request
 * context, returns the id as x-request-id, and writes one access line:
 * method, path (no query string), status, duration, user, platform. Health
 * checks are skipped to keep the free log allowance for real traffic.
 */
export const requestContext: MiddlewareHandler<AppEnv> = async (c, next) => {
  const requestId = c.req.header("cf-ray") ?? crypto.randomUUID();
  const { platform, version } = parseClient(c.req.header(CLIENT_HEADER));
  const ctx = { requestId, platform, version, method: c.req.method, path: c.req.path, startedAt: Date.now() };
  await runWithContext(ctx, async () => {
    await next();
    c.header(REQUEST_ID_HEADER, requestId);
    if (c.req.path === "/api/health") return;
    const status = c.res.status;
    log(status >= 500 ? "error" : status >= 400 ? "warn" : "info", "http.request", {
      method: c.req.method,
      path: c.req.routePath && !c.req.routePath.includes("*") ? c.req.routePath : c.req.path,
      status,
      durationMs: Date.now() - (currentContext()?.startedAt ?? Date.now()),
    });
  });
};
