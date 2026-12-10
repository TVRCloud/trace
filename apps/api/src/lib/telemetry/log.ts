import { redact } from "@trace/shared/telemetry";
import { currentContext } from "./request-context";

type Level = "debug" | "info" | "warn" | "error";

/**
 * One structured JSON line to Workers Logs (ADR 0019). Every line carries the
 * request id, platform, version and user id from the request context, and
 * the fields pass through `redact`, so passwords, tokens, emails and amounts
 * can't end up in the logs. `event` is a fixed dotted name, e.g.
 * "auth.sign_in", "http.request", "job.failed".
 */
export function log(level: Level, event: string, fields: Record<string, unknown> = {}, opts: { anonymous?: boolean } = {}) {
  const ctx = currentContext();
  const line = {
    level,
    event,
    ts: Date.now(),
    requestId: ctx?.requestId,
    // anonymous: a line that must not be tied to a person (ADR 0030).
    userId: opts.anonymous ? undefined : ctx?.userId,
    platform: ctx?.platform,
    version: ctx?.version,
    ...(redact(fields) as Record<string, unknown>),
  };
  const text = JSON.stringify(line);
  if (level === "error") console.error(text);
  else if (level === "warn") console.warn(text);
  else console.log(text);
}
