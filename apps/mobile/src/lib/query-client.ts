import { MutationCache, QueryCache, QueryClient } from "@tanstack/react-query";
import { reporter } from "./telemetry/reporter";

// Unexpected failures (code bugs, 5xx) are reported; expected ones (4xx:
// validation, signed out, not found) are handled by the UI (ADR 0019).
function reportUnexpected(error: unknown) {
  const status = (error as { status?: number } | null)?.status;
  if (typeof status === "number" && status < 500) return;
  reporter.captureError(error, { tags: { source: "query" } });
}

export const queryClient = new QueryClient({
  queryCache: new QueryCache({ onError: reportUnexpected }),
  mutationCache: new MutationCache({ onError: reportUnexpected }),
});
