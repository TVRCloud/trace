import { QueryClient } from "@tanstack/react-query";

// Data stays fresh for a minute and isn't refetched on every window focus:
// no refetch storms (docs/performance.md rule 1). Mutations refresh only the
// queries they touch.
export const queryClient = new QueryClient({
  defaultOptions: {
    queries: { staleTime: 60_000, refetchOnWindowFocus: false, retry: 1 },
  },
});
