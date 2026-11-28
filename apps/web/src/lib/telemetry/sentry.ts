import { type ErrorReporter, scrubBreadcrumb, scrubSentryEvent } from "@trace/shared/telemetry";

/**
 * Sentry adapter for the web app (ADR 0019). Loaded with a dynamic import
 * after first paint, so the SDK never slows the first screen. Personal data
 * collection is off (dataCollection), every event and breadcrumb is scrubbed, the
 * user is their id only, and no performance tracing or session replay is
 * collected (free plan, privacy).
 */
export async function loadSentryReporter(options: { dsn: string; release: string }): Promise<ErrorReporter> {
  const Sentry = await import("@sentry/react");
  Sentry.init({
    dsn: options.dsn,
    release: options.release,
    environment: import.meta.env.MODE,
    // Collect no personal data automatically: no user fields, cookies,
    // headers, bodies or query strings (Sentry v11's replacement for sendDefaultPii).
    dataCollection: { userInfo: false, cookies: false, httpHeaders: false, httpBodies: [], urlQueryParams: false },
    tracesSampleRate: 0,
    beforeSend: (event) => scrubSentryEvent(event),
    beforeBreadcrumb: (crumb) => (crumb.category === "console" ? null : scrubBreadcrumb(crumb)),
  });
  Sentry.setTag("platform", "web");
  return {
    captureError(error, context = {}) {
      Sentry.withScope((scope) => {
        if (context.route) scope.setTag("route", context.route);
        if (context.requestId) scope.setTag("requestId", context.requestId);
        for (const [k, v] of Object.entries(context.tags ?? {})) if (v !== undefined) scope.setTag(k, v);
        if (context.extra) scope.setExtras(context.extra);
        Sentry.captureException(error);
      });
    },
    setUser: (id) => Sentry.setUser(id ? { id } : null),
    setRoute: (route) => Sentry.setTag("route", route),
    breadcrumb: (message, data) => Sentry.addBreadcrumb({ message, data, level: "info" }),
  };
}
