import { createBufferedReporter, isConfigured, noopReporter } from "@trace/shared/telemetry";
import { loadSentryReporter } from "./sentry";

/** The web app's release, set at build time (git commit), "dev" locally. */
export const RELEASE = `web@${__APP_RELEASE__}`;

/**
 * The web app's error reporter (ADR 0019). Code anywhere imports this and
 * calls reporter.captureError(...); it never imports a vendor SDK.
 */
export const reporter = createBufferedReporter();

/**
 * The one switch for web error tracking. To move off Sentry, write
 * ./<service>.ts returning an ErrorReporter and change the load call below.
 */
async function loadReporter() {
  const dsn = import.meta.env.VITE_SENTRY_DSN as string | undefined;
  if (!isConfigured(dsn)) return noopReporter;
  return loadSentryReporter({ dsn, release: RELEASE });
}

/**
 * Starts error tracking after first paint. Until the SDK has loaded, our own
 * listeners catch uncaught errors and rejections into the queue; after that
 * the SDK's handlers take over (so nothing is reported twice).
 */
export function startTelemetry() {
  const onError = (e: ErrorEvent) => reporter.captureError(e.error ?? e.message);
  const onRejection = (e: PromiseRejectionEvent) => reporter.captureError(e.reason);
  window.addEventListener("error", onError);
  window.addEventListener("unhandledrejection", onRejection);

  const load = () => {
    void loadReporter()
      .catch(() => noopReporter)
      .then((loaded) => {
        window.removeEventListener("error", onError);
        window.removeEventListener("unhandledrejection", onRejection);
        reporter.attach(loaded);
      });
  };
  if ("requestIdleCallback" in window) window.requestIdleCallback(load, { timeout: 4000 });
  else setTimeout(load, 2000);
}
