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
    // anonymous (ADR 0030): nothing that ties the line to a person or to their request line.
    ts: opts.anonymous ? Math.floor(Date.now() / 86_400_000) * 86_400_000 : Date.now(),
    requestId: opts.anonymous ? undefined : ctx?.requestId,
    userId: opts.anonymous ? undefined : ctx?.userId,
    platform: opts.anonymous ? undefined : ctx?.platform,
    version: opts.anonymous ? undefined : ctx?.version,
    ...(redact(fields) as Record<string, unknown>),
  };
  const text = JSON.stringify(line);
  if (level === "error") console.error(text);
  else if (level === "warn") console.warn(text);
  else console.log(text);
}
