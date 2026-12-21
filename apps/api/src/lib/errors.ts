import { z } from "@hono/zod-openapi";
import {
  type ApiErrorBody,
  type ErrorIssue,
  ErrorCode,
  codeForStatus,
  isApiErrorBody,
  messageForStatus,
} from "@trace/shared";
import type { Context, ErrorHandler, NotFoundHandler } from "hono";
import { routePath } from "hono/route";
import { HTTPException } from "hono/http-exception";
import type { ContentfulStatusCode } from "hono/utils/http-status";
import { log } from "./telemetry/log";
import { createReporter } from "./telemetry/reporter";

// Every error leaves the API as { code, message, issues? } (ADR 0016).

/** OpenAPI schema for the error body; routes list it under their error statuses. */
export const ErrorSchema = z
  .object({
    code: z.string().openapi({ example: ErrorCode.VALIDATION_ERROR }),
    message: z.string().openapi({ example: "Some details are missing or not valid." }),
    issues: z
      .array(z.object({ path: z.string(), message: z.string() }))
      .optional()
      .openapi({ description: "Field problems, only with VALIDATION_ERROR" }),
  })
  .openapi("Error");

/** `responses` entries for a route's error statuses, e.g. `...errorResponses(400, 401)`. */
export function errorResponses<S extends ContentfulStatusCode>(...statuses: S[]) {
  return Object.fromEntries(
    statuses.map((status) => [
      status,
      { description: messageForStatus(status), content: { "application/json": { schema: ErrorSchema } } },
    ]),
  ) as Record<S, { description: string; content: { "application/json": { schema: typeof ErrorSchema } } }>;
}

export function errorBody(code: string, message: string, issues?: ErrorIssue[]): ApiErrorBody {
  return issues?.length ? { code, message, issues } : { code, message };
}

/** Send an error from a route or middleware. */
export function apiError(
  c: Context,
  status: ContentfulStatusCode,
  code: string,
  message = messageForStatus(status),
  issues?: ErrorIssue[],
) {
  return c.json(errorBody(code, message, issues), status);
}

/** Unknown routes: JSON instead of Hono's plain-text 404. */
export const notFound: NotFoundHandler = (c) => apiError(c, 404, ErrorCode.NOT_FOUND, "No such endpoint.");

/**
 * Anything thrown: HTTPException keeps its status; everything else is a 500
 * with a generic message. The real error goes to Workers logs only, never to
 * the client.
 */
export const onError: ErrorHandler = (err, c) => {
  if (err instanceof HTTPException) {
    return apiError(c, err.status as ContentfulStatusCode, codeForStatus(err.status), err.message || undefined);
  }
  // Redacted log line (tied to the request id), and the error tracker, which
  // sends after the response through waitUntil.
  log("error", "http.unhandled_error", { error: err });
  let waitUntil = (_p: Promise<unknown>) => {};
  try {
    waitUntil = (p) => c.executionCtx.waitUntil(p);
  } catch {
    // No execution context (tests).
  }
  createReporter(c.env, waitUntil).captureError(err, { route: routePath(c) });
  return apiError(c, 500, ErrorCode.INTERNAL_ERROR);
};

/**
 * Better Auth packs validation problems into one message:
 * "[body.email] Invalid email address; [body.password] Invalid input: ..."
 * Split it into per-field issues so forms can show each next to its field.
 */
export function parseValidationIssues(message: string): ErrorIssue[] {
  const issues: ErrorIssue[] = [];
  for (const part of message.split("; ")) {
    const match = /^\[(?:body|query|params)\.?([^\]]*)\]\s*(.+)$/.exec(part.trim());
    if (match) issues.push({ path: match[1] ?? "", message: match[2]! });
  }
  return issues;
}

/**
 * Brings a Better Auth error response into our shape: adds a code when it has
 * none (its 429), fills an empty body (its unknown-route 404), splits
 * validation messages into issues, and sets the standard Retry-After header.
 */
export async function normalizeAuthError(response: Response): Promise<Response> {
  const status = response.status as ContentfulStatusCode;
  let raw: unknown;
  try {
    raw = JSON.parse(await response.text());
  } catch {
    raw = null;
  }
  const source = (raw && typeof raw === "object" ? raw : {}) as Partial<ApiErrorBody>;

  const code = status === 429 ? ErrorCode.RATE_LIMITED : (source.code ?? codeForStatus(status));
  let message = typeof source.message === "string" && source.message ? source.message : messageForStatus(status);
  let issues: ErrorIssue[] | undefined;
  if (code === ErrorCode.VALIDATION_ERROR) {
    issues = parseValidationIssues(message);
    if (issues.length) message = messageForStatus(400);
  }
  if (status === 429) message = messageForStatus(429);

  const headers = new Headers(response.headers);
  headers.set("content-type", "application/json");
  headers.delete("content-length");
  const retryAfter = headers.get("x-retry-after");
  if (retryAfter && !headers.has("retry-after")) headers.set("retry-after", retryAfter);

  const body = errorBody(code, message, issues);
  return new Response(JSON.stringify(isApiErrorBody(body) ? body : errorBody(codeForStatus(status), messageForStatus(status))), {
    status,
    headers,
  });
}
