import { ErrorCode, codeForStatus, isApiErrorBody } from "@trace/shared/errors";

// One error type for every call to the API (ADR 0016), and the plain copy the
// UI shows for it (states.md section 3). Features never write their own.

export type ErrorIssue = { path: string; message: string };

/** Codes for failures that never reached the API. */
export const NETWORK = "NETWORK";
export const TIMEOUT = "TIMEOUT";

/**
 * A failed call. `status` is 0 when the request never got an answer
 * (`network`: offline, DNS, reset; `timeout`: no reply in time, so the write
 * may or may not have landed and only a same-id retry can tell).
 */
export class ApiError extends Error {
  readonly status: number;
  readonly code: string;
  readonly issues: ErrorIssue[];
  readonly network: boolean;
  readonly timeout: boolean;
  /** Seconds from Retry-After on a 429, when the server sent one. */
  readonly retryAfterSeconds: number | null;
  /** The API's request id (x-request-id), shown as the reference. */
  readonly requestId: string | null;
  /** The whole error body, for codes that carry more (a 409 carries the current row). */
  readonly body: unknown;

  constructor(init: {
    status: number;
    code: string;
    message: string;
    issues?: ErrorIssue[];
    timeout?: boolean;
    retryAfterSeconds?: number | null;
    requestId?: string | null;
    body?: unknown;
  }) {
    super(init.message);
    this.name = "ApiError";
    this.status = init.status;
    this.code = init.code;
    this.issues = init.issues ?? [];
    this.network = init.status === 0;
    this.timeout = init.timeout ?? false;
    this.retryAfterSeconds = init.retryAfterSeconds ?? null;
    this.requestId = init.requestId ?? null;
    this.body = init.body;
  }
}

export function isApiError(error: unknown): error is ApiError {
  return error instanceof ApiError;
}

/** True when the request got no answer (offline, dropped, timed out). */
export function isNetworkError(error: unknown): boolean {
  return error instanceof ApiError && error.network;
}

/**
 * Turns what `fetch` throws into an ApiError: a TypeError ("Failed to fetch")
 * is a network failure, an abort from our timeout is a timeout. Anything else
 * (a bug) is returned as it is.
 */
export function toApiError(error: unknown): unknown {
  if (error instanceof ApiError) return error;
  const name = (error as { name?: string } | null)?.name;
  if (name === "TimeoutError") return new ApiError({ status: 0, code: TIMEOUT, message: "No reply in time.", timeout: true });
  if (name === "AbortError") {
    // Our per-request timeout aborts with a TimeoutError reason; a plain abort is a cancelled read.
    const reason = (error as { cause?: unknown }).cause;
    if ((reason as { name?: string } | null)?.name === "TimeoutError") return new ApiError({ status: 0, code: TIMEOUT, message: "No reply in time.", timeout: true });
    return error;
  }
  if (error instanceof TypeError) return new ApiError({ status: 0, code: NETWORK, message: "No connection." });
  return error;
}

/** Seconds from a Retry-After header (seconds or an HTTP date), or null when there is none or it can't be read. */
export function parseRetryAfter(value: string | null): number | null {
  if (!value) return null;
  const seconds = Number(value);
  if (Number.isFinite(seconds)) return Math.max(0, Math.round(seconds));
  const at = Date.parse(value);
  return Number.isNaN(at) ? null : Math.max(0, Math.round((at - Date.now()) / 1000));
}

type ResponseLike = { ok: boolean; status: number; headers?: Headers; json(): Promise<unknown> };

/** Builds the ApiError for a non-2xx answer. */
export async function readError(res: ResponseLike): Promise<ApiError> {
  const body: unknown = await res.json().catch(() => null);
  const headers = res.headers;
  const common = {
    status: res.status,
    retryAfterSeconds: parseRetryAfter(headers?.get("retry-after") ?? null),
    requestId: headers?.get("x-request-id") ?? null,
    body,
  };
  if (isApiErrorBody(body)) return new ApiError({ ...common, code: body.code, message: body.message, issues: body.issues });
  return new ApiError({ ...common, code: codeForStatus(res.status), message: "Something went wrong. Try again." });
}

/**
 * The body of a 2xx answer, or an ApiError. Takes the response or its promise,
 * so a fetch that throws (offline) becomes an ApiError too.
 */
export async function ok<T>(response: ResponseLike | Promise<ResponseLike>): Promise<T> {
  let res: ResponseLike;
  try {
    res = await response;
  } catch (error) {
    throw toApiError(error);
  }
  if (!res.ok) throw await readError(res);
  if (res.status === 204) return undefined as T;
  return (await res.json().catch(() => null)) as T;
}

/** Waits for the response and throws on failure, ignoring the body (deletes). */
export async function okEmpty(response: ResponseLike | Promise<ResponseLike>): Promise<void> {
  await ok<unknown>(response);
}

/** The current row a 409 CONFLICT carries (the edit's base changed elsewhere), when the API sent one. */
export function conflictCurrent<T>(error: unknown): T | null {
  if (!(error instanceof ApiError) || error.code !== ErrorCode.CONFLICT) return null;
  const body = error.body as Record<string, unknown> | null;
  if (!body || typeof body !== "object") return null;
  const current = body.current;
  return current && typeof current === "object" ? (current as T) : null;
}

/** True for a 409 that means "changed on another device": CONFLICT with the current row (a duplicate is CONFLICT without one). */
export function isStaleConflict(error: unknown): boolean {
  return error instanceof ApiError && error.status === 409 && conflictCurrent(error) !== null;
}

/** "Wait a minute and try again." or "Wait 15 minutes and try again.", from a 429's Retry-After. */
export function waitText(seconds: number | null): string {
  if (seconds === null || seconds <= 60) return "Wait a minute and try again.";
  const minutes = Math.ceil(seconds / 60);
  return `Wait ${minutes} minutes and try again.`;
}

/**
 * Plain copy for a failure (states.md section 3): what happened and what to
 * do, never "Failed to fetch" or a raw code. `action` is the verb phrase the
 * person tried, like "save the transaction" or "load your accounts".
 */
export function describeError(error: unknown, action: string): string {
  if (!(error instanceof ApiError)) return `Couldn't ${action}. Try again.`;
  if (error.timeout) return `Couldn't ${action}: the connection is too slow. Try again.`;
  if (error.network) return `Couldn't ${action}. Check your connection and try again.`;
  if (error.status === 401) return "You've been signed out. Sign in to continue. Your changes are kept.";
  if (error.status === 403) return error.code === ErrorCode.SESSION_NOT_FRESH ? "For your security, sign in again to continue." : "You don't have access to this.";
  if (error.status === 404) return "This no longer exists. It may have been deleted on another device.";
  if (isStaleConflict(error)) return "Changed on another device. Showing the latest.";
  if (error.status === 429) return `Too many tries. ${waitText(error.retryAfterSeconds)}`;
  if (error.status >= 500) return "Something went wrong on our side. Your data is safe. Try again in a minute.";
  // Other 4xx carry a message written for people (validation, IN_USE, LIMIT_REACHED).
  return error.message || `Couldn't ${action}. Try again.`;
}

/** True when trying the same thing again can help (shows Retry). */
export function canRetry(error: unknown): boolean {
  if (!(error instanceof ApiError)) return true;
  return error.network || error.status === 429 || error.status >= 500 || error.status === 0;
}

/** True for failures that are bugs or server faults (reported); 4xx and lost connections are expected. */
export function isUnexpected(error: unknown): boolean {
  if (error instanceof ApiError) return !error.network && error.status >= 500;
  // A cancelled read is not a failure.
  if ((error as { name?: string } | null)?.name === "AbortError") return false;
  return true;
}
