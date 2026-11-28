import { type ErrorReporter, scrubBreadcrumb, scrubSentryEvent } from "@trace/shared/telemetry";

/**
 * Sentry adapter for the Android app (ADR 0019). Personal data is off
 * (sendDefaultPii false), every event and breadcrumb is scrubbed, the user is
 * their id only, and there's no tracing, replay, screenshot or view
 * hierarchy (free plan, privacy: screens show balances). In Expo Go the native
 * layer isn't available, so it runs JavaScript-only there.
 */
export async function loadSentryReporter(options: { dsn: string; release: string; dist?: string; native: boolean }): Promise<ErrorReporter> {
  const Sentry = await import("@sentry/react-native");
  Sentry.init({
    dsn: options.dsn,
    release: options.release,
    // Matches the source maps the Android workflow uploads (ADR 0022).
    dist: options.dist,
    environment: __DEV__ ? "development" : "production",
    enableNative: options.native,
    sendDefaultPii: false,
    tracesSampleRate: 0,
    attachScreenshot: false,
    attachViewHierarchy: false,
    beforeSend: (event) => scrubSentryEvent(event),
    beforeBreadcrumb: (crumb) => (crumb.category === "console" ? null : scrubBreadcrumb(crumb)),
  });
  Sentry.setTag("platform", "android");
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
