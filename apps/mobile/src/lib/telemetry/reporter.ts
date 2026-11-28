import { createBufferedReporter, formatClient, isConfigured, noopReporter } from "@trace/shared/telemetry";
import Constants, { ExecutionEnvironment } from "expo-constants";
import { loadSentryReporter } from "./sentry";

/** App version from app.json, used in the client header and error reports. */
export const APP_VERSION = Constants.expoConfig?.version ?? "dev";
/** Sent on every API call so server logs say which app and version made it (ADR 0019). */
export const CLIENT = formatClient("android", APP_VERSION);

/** The app's error reporter. Code imports this, never a vendor SDK. */
export const reporter = createBufferedReporter();

/**
 * The one switch for mobile error tracking. To move off Sentry, write
 * ./<service>.ts returning an ErrorReporter and change the load call below.
 */
async function loadReporter() {
  const dsn = process.env.EXPO_PUBLIC_SENTRY_DSN;
  if (!isConfigured(dsn)) return noopReporter;
  return loadSentryReporter({
    dsn,
    release: `android@${APP_VERSION}`,
    dist: Constants.expoConfig?.android?.versionCode ? String(Constants.expoConfig.android.versionCode) : undefined,
    native: Constants.executionEnvironment !== ExecutionEnvironment.StoreClient,
  });
}

/** Starts error tracking once, at app start; errors before it loads are queued. */
export function startTelemetry() {
  void loadReporter()
    .catch(() => noopReporter)
    .then((loaded) => reporter.attach(loaded));
}
