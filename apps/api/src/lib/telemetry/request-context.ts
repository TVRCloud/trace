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
  startedAt: number;
};

const storage = new AsyncLocalStorage<RequestContext>();

export function runWithContext<T>(ctx: RequestContext, fn: () => T): T {
  return storage.run(ctx, fn);
}

export function currentContext(): RequestContext | undefined {
  return storage.getStore();
}

/** Records who the request belongs to, so later log lines and errors name them. */
export function setRequestUser(userId: string | undefined | null) {
  const ctx = storage.getStore();
  if (ctx && userId) ctx.userId = userId;
}
