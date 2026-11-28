import { type ErrorContext, type ErrorReporter, redact, toSafeError } from "@trace/shared/telemetry";
import { currentContext } from "./request-context";
import { parseStack } from "./stack";

/**
 * Sentry adapter for the Worker, without the Sentry SDK: errors are posted as
 * one envelope with fetch (Sentry's documented ingest format), inside
 * waitUntil so the response never waits. Nothing runs on requests that don't
 * fail, which keeps the 10 ms CPU budget for the requests that matter. Data is
 * redacted first and carries the user id only (sendDefaultPii off).
 */
export function createSentryReporter(dsn: string, options: { release: string; waitUntil: (p: Promise<unknown>) => void }): ErrorReporter {
  const url = new URL(dsn);
  const key = url.username;
  const projectId = url.pathname.replace(/\//g, "");
  const endpoint = `${url.protocol}//${url.host}/api/${projectId}/envelope/?sentry_key=${key}&sentry_version=7`;
  let route: string | undefined;

  return {
    captureError(error: unknown, context: ErrorContext = {}) {
      try {
        const ctx = currentContext();
        const err = toSafeError(error);
        const eventId = crypto.randomUUID().replace(/-/g, "");
        const event = {
          event_id: eventId,
          timestamp: Date.now() / 1000,
          platform: "javascript",
          level: "error",
          release: options.release,
          environment: "production",
          logger: "api",
          transaction: context.route ?? route ?? ctx?.path,
          user: ctx?.userId ? { id: ctx.userId } : undefined,
          tags: redact({
            platform: "api",
            client: ctx ? `${ctx.platform}/${ctx.version}` : undefined,
            method: ctx?.method,
            requestId: context.requestId ?? ctx?.requestId,
            ...context.tags,
          }),
          extra: context.extra ? redact(context.extra) : undefined,
          exception: { values: [{ type: err.name, value: err.message, stacktrace: { frames: parseStack(err.stack) } }] },
        };
        const body = `${JSON.stringify({ event_id: eventId, sent_at: new Date().toISOString() })}\n${JSON.stringify({ type: "event" })}\n${JSON.stringify(event)}`;
        options.waitUntil(
          fetch(endpoint, { method: "POST", headers: { "content-type": "application/x-sentry-envelope" }, body }).catch(() => {}),
        );
      } catch {
        // Reporting must never break the request.
      }
    },
    setUser() {
      // The user comes from the request context, per request.
    },
    setRoute(r) {
      route = r;
    },
    breadcrumb() {
      // Server events are already in Workers Logs, tied by request id.
    },
  };
}
