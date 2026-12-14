import type { ReactNode } from "react";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { useElapsed } from "@/hooks/use-elapsed";
import { SLOW_LOAD_MS } from "@/lib/retry";
import { PageError } from "./page-error";
import { Reserved } from "./reserved";

type QueryLike<T> = {
  data: T | undefined;
  error: unknown;
  isPending: boolean;
  isError: boolean;
  isRefetching?: boolean;
  refetch: () => unknown;
};

/**
 * One query's states, in one place (states.md sections 1 to 5):
 * - loading: the `skeleton` (shaped like the content) holds its space from the first paint, invisible for 300 ms,
 *   then shown for at least 500 ms; after 5 s, "Still loading, your connection seems slow".
 * - error with nothing to show: the in-page error with Retry and the reference.
 * - empty: the `empty` slot, only once data has arrived (never while loading).
 * - data: `children(data)`. A failed refresh keeps the data on screen.
 */
export function QueryState<T>({
  query,
  what,
  skeleton,
  empty,
  isEmpty,
  children,
}: {
  query: QueryLike<T>;
  /** What the query loads, as a verb phrase for the error: "load your budgets". */
  what: string;
  skeleton: ReactNode;
  empty?: ReactNode;
  isEmpty?: (data: T) => boolean;
  children: (data: T) => ReactNode;
}) {
  const showSkeleton = useDelayedLoading(query.isPending);
  const slow = useElapsed(query.isPending, SLOW_LOAD_MS);

  if (query.data === undefined) {
    if (query.isError) return <PageError error={query.error} what={what} onRetry={() => void query.refetch()} retrying={query.isRefetching} />;
    // Before 300 ms the skeleton is laid out but invisible, so the page never jumps when the data arrives.
    return (
      <div className="flex flex-col gap-3">
        <Reserved visible={showSkeleton}>{skeleton}</Reserved>
        {slow ? (
          <p role="status" className="text-center text-footnote text-ink2">
            Still loading, your connection seems slow.
          </p>
        ) : null}
      </div>
    );
  }
  // The skeleton stays its minimum time so the swap never flickers.
  if (showSkeleton) return <>{skeleton}</>;
  if (empty !== undefined && isEmpty?.(query.data)) return <>{empty}</>;
  return <>{children(query.data)}</>;
}
