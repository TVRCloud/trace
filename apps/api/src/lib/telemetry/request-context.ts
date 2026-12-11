// eslint-disable-next-line @typescript-eslint/triple-slash-reference -- ambient module types must reach web and mobile, which type-check this file through @trace/api-client
/// <reference path="../../types/async-hooks.d.ts" />
import { AsyncLocalStorage } from "node:async_hooks";

/** What every log line and error report for one request carries (ADR 0019). */
export type RequestContext = {
  requestId: string;
  platform: string;
  version: string;
  method: string;
  /** The route pattern or path, never the query string. */
  path: string;
  /** Set once the session is known; the random user id only. */
  userId?: string;
  /** Session id and role, set by the admin guard (ADR 0021). */
  sessionId?: string;
  role?: string;
  startedAt: number;
  /** The Worker's waitUntil for this request: work that may finish after the response is sent (mail). */
  waitUntil?: (promise: Promise<unknown>) => void;
};

const storage = new AsyncLocalStorage<RequestContext>();

export function runWithContext<T>(ctx: RequestContext, fn: () => T): T {
  return storage.run(ctx, fn);
}

export function currentContext(): RequestContext | undefined {
  return storage.getStore();
}

/**
 * Runs `promise` after the response when the Worker allows it (waitUntil), so a
 * slow call such as sending mail never holds the request. Outside a request (tests,
 * cron) the promise simply runs on. It must handle its own errors.
 */
export function runInBackground(promise: Promise<unknown>) {
  storage.getStore()?.waitUntil?.(promise);
}

/** Records the admin's session and role for the permission checks that follow. */
export function setRequestSession(sessionId: string, role: unknown) {
  const ctx = storage.getStore();
  if (!ctx) return;
  ctx.sessionId = sessionId;
  ctx.role = typeof role === "string" ? role : undefined;
}

/** Records who the request belongs to, so later log lines and errors name them. */
export function setRequestUser(userId: string | undefined | null) {
  const ctx = storage.getStore();
  if (ctx && userId) ctx.userId = userId;
}
