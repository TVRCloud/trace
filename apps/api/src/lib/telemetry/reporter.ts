import { type ErrorReporter, isConfigured, noopReporter } from "@trace/shared/telemetry";
import type { Bindings } from "../../env";
import { createSentryReporter } from "./sentry";

/** Bumped with releases; tags every error so a regression points at its version. */
export const API_RELEASE = "api@0.6.0";

/**
 * The one switch for the API's error tracking (ADR 0019). To move off Sentry,
 * write telemetry/<service>.ts returning an ErrorReporter and change the
 * return line below. Nothing else in the API knows which service is used.
 */
export function createReporter(env: Pick<Bindings, "SENTRY_DSN"> | undefined, waitUntil: (p: Promise<unknown>) => void): ErrorReporter {
  if (!isConfigured(env?.SENTRY_DSN)) return noopReporter;
  return createSentryReporter(env!.SENTRY_DSN!, { release: API_RELEASE, waitUntil });
}
