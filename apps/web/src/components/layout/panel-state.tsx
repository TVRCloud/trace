import type { ReactNode } from "react";
import { CardError } from "@/components/feedback/card-error";
import { Reserved } from "@/components/feedback/reserved";
import { Panel } from "@/components/layout/panel";
import { Skeleton } from "@/components/ui/skeleton";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { cn } from "@/lib/utils";

type QueryLike<T> = { data?: T; error?: unknown; isPending: boolean; isError: boolean; isFetching: boolean; refetch: () => unknown };

/**
 * A panel's skeleton: the panel's own frame with a status for screen readers and bones where the content goes.
 * Give `children` the bones in the real layout (use `Skeleton` and `SkeletonText` at the real sizes) so nothing
 * shifts when the data arrives (states.md section 2).
 */
export function PanelSkeleton({ label, children, className }: { label: string; children: ReactNode; className?: string }) {
  return (
    <Panel as="div" aria-busy="true" className={className}>
      <span className="sr-only" role="status">
        {label}
      </span>
      <div aria-hidden="true" className="flex h-full flex-col gap-4">
        {children}
      </div>
    </Panel>
  );
}

/** A bone for a panel title (the height of the real h2 line). */
export function TitleBone({ className }: { className?: string }) {
  return <Skeleton className={cn("h-5 w-[40%]", className)} />;
}

/**
 * One query's states for a Home panel (states.md sections 1 to 5), at the panel's own scope: the `skeleton` holds its
 * space from the first paint (invisible for 300 ms, then at least 500 ms on screen), a failure with nothing to show is
 * a message with Retry inside the panel, and `children(data)` is the content. A failed refresh keeps the data on screen.
 */
export function PanelState<T>({ query, what, skeleton, className, children }: { query: QueryLike<T>; what: string; skeleton: ReactNode; className?: string; children: (data: T) => ReactNode }) {
  const showSkeleton = useDelayedLoading(query.isPending);
  if (query.data === undefined) {
    if (query.isError) {
      return (
        <Panel as="div" className={className}>
          <CardError error={query.error} what={what} onRetry={() => void query.refetch()} retrying={query.isFetching} />
        </Panel>
      );
    }
    return <Reserved visible={showSkeleton}>{skeleton}</Reserved>;
  }
  if (showSkeleton) return <>{skeleton}</>;
  return <>{children(query.data)}</>;
}
