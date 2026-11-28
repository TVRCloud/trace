import { MutationCache, QueryCache, QueryClient } from "@tanstack/react-query";
import { reporter } from "./telemetry/reporter";

// Data stays fresh for a minute and isn't refetched on every window focus:
// no refetch storms (docs/performance.md rule 1). Mutations refresh only the
// queries they touch.
// Unexpected failures (code bugs, 5xx) are reported; expected ones (4xx:
// validation, signed out, not found) are handled by the UI and not reported.
function reportUnexpected(error: unknown) {
  const status = (error as { status?: number } | null)?.status;
  if (typeof status === "number" && status < 500) return;
  reporter.captureError(error, { tags: { source: "query" } });
}

export const queryClient = new QueryClient({
  queryCache: new QueryCache({ onError: reportUnexpected }),
  mutationCache: new MutationCache({ onError: reportUnexpected }),
  defaultOptions: {
    queries: { staleTime: 60_000, refetchOnWindowFocus: false, retry: 1 },
  },
});
