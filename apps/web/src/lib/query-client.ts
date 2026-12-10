import { MutationCache, QueryCache, QueryClient } from "@tanstack/react-query";
import { canRetry, describeError, isUnexpected } from "./api-error";
import { reporter } from "./telemetry/reporter";

declare module "@tanstack/react-query" {
  interface Register {
    mutationMeta: {
      /** What the person tried, for the default error toast: "save the budget". */
      action?: string;
      /** The form shows the error itself (inline): no toast, so it never shows twice. */
      inline?: boolean;
    };
  }
}

/**
 * Unexpected failures (code bugs, 5xx) are reported; expected ones (4xx:
 * validation, signed out, not found; a lost connection) are handled by the UI
 * and not reported (coding.md, ADR 0019).
 */
export function reportUnexpected(error: unknown, source: "query" | "mutation") {
  if (!isUnexpected(error)) return;
  reporter.captureError(error, { tags: { source } });
}

/**
 * Every failed write says so (states.md section 3): a mutation without its
 * own onError, and not marked `meta.inline`, gets a toast in plain words.
 * Sonner loads on demand, so it stays out of the first bundle.
 */
function toastFailure(error: unknown, action: string) {
  // 401 is handled by the sign-in dialog, which retries the same request.
  if ((error as { status?: number }).status === 401) return;
  void import("sonner").then(({ toast }) => toast.error(describeError(error, action)));
}

// Data stays fresh for a minute and isn't refetched on every window focus:
// no refetch storms (docs/performance.md rule 1). Mutations refresh only the
// queries they touch. A read tries once more only when trying can help.
export const queryClient = new QueryClient({
  queryCache: new QueryCache({ onError: (error) => reportUnexpected(error, "query") }),
  mutationCache: new MutationCache({
    onError: (error, _variables, _context, mutation) => {
      reportUnexpected(error, "mutation");
      if (mutation.options.onError || mutation.meta?.inline) return;
      toastFailure(error, mutation.meta?.action ?? "save");
    },
  }),
  defaultOptions: {
    queries: {
      staleTime: 60_000,
      refetchOnWindowFocus: false,
      retry: (count, error) => count < 1 && canRetry(error),
    },
  },
});
