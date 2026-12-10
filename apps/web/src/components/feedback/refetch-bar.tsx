import { useIsFetching } from "@tanstack/react-query";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";

/**
 * A thin line at the top while data already on screen refreshes (states.md
 * section 2): the data stays, nothing swaps back to a skeleton. Waits 300 ms
 * so a quick refresh shows nothing. Under reduce motion the line holds still.
 */
export function RefetchBar() {
  // Only refreshes of queries that already have data; first loads show skeletons instead.
  const fetching = useIsFetching({ predicate: (q) => q.state.data !== undefined && q.state.fetchStatus === "fetching" });
  const shown = useDelayedLoading(fetching > 0);
  if (!shown) return null;
  return (
    <div role="progressbar" aria-label="Refreshing" className="pointer-events-none fixed inset-x-0 top-0 z-50 h-0.5 overflow-hidden bg-line2">
      <div className="h-full w-2/5 bg-link motion-safe:animate-[refetch-slide_1.2s_var(--ease-settle)_infinite]" />
    </div>
  );
}
