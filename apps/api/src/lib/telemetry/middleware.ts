import { CLIENT_HEADER, parseClient, REQUEST_ID_HEADER } from "@trace/shared/telemetry";
import type { Context, MiddlewareHandler } from "hono";
import { routePath } from "hono/route";
import type { AppEnv } from "../router";
import { log } from "./log";
import { currentContext, runWithContext } from "./request-context";
import { safePath } from "./safe-path";

/** The request's waitUntil, or undefined where Hono has no execution context (tests call app.request without one). */
function waitUntilOf(c: Context): ((promise: Promise<unknown>) => void) | undefined {
  try {
    const exec = c.executionCtx;
    return (promise) => exec.waitUntil(promise);
  } catch {
    // Hono throws when there is no execution context: nothing to extend, so background work just runs on.
    return undefined;
  }
}

/**
 * First middleware on every request: gives it an id (Cloudflare's ray id
 * when present), reads the client header, runs the rest inside the request
 * context, returns the id as x-request-id, and writes one access line:
 * method, path (no query string, secret segments masked), status, duration, user, platform. Health
 * checks are skipped to keep the free log allowance for real traffic.
 */
export const requestContext: MiddlewareHandler<AppEnv> = async (c, next) => {
  const requestId = c.req.header("cf-ray") ?? crypto.randomUUID();
  const { platform, version } = parseClient(c.req.header(CLIENT_HEADER));
  const ctx = {
    requestId,
    platform,
    version,
    method: c.req.method,
    path: safePath(c.req.path),
    startedAt: Date.now(),
    waitUntil: waitUntilOf(c),
  };
  await runWithContext(ctx, async () => {
    await next();
    c.header(REQUEST_ID_HEADER, requestId);
    if (c.req.path === "/api/health") return;
    const status = c.res.status;
    const pattern = routePath(c);
    log(status >= 500 ? "error" : status >= 400 ? "warn" : "info", "http.request", {
      method: c.req.method,
      // The route pattern when there is one; otherwise the path with any secret segment masked.
      path: pattern && !pattern.includes("*") ? pattern : safePath(c.req.path),
      status,
      durationMs: Date.now() - (currentContext()?.startedAt ?? Date.now()),
    });
  });
};
