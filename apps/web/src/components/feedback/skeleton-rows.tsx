import { Skeleton } from "@/components/ui/skeleton";
import { cn } from "@/lib/utils";

function SkeletonRow() {
  // The same box as `ListRow`: a size-10 circle, min-h-15, the same gaps and padding, so a list never shifts.
  return (
    <div className="grid min-h-15 grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-x-3.5 px-3 py-2.5" aria-hidden="true">
      <Skeleton className="size-10 rounded-full" />
      <div className="flex min-w-0 flex-col gap-2">
        <Skeleton className="h-3.5 w-[45%]" />
        <Skeleton className="h-3 w-[30%]" />
      </div>
      <Skeleton className="h-4 w-16 sm:w-20" />
    </div>
  );
}

/** The `ListGroupHeader`'s box (px-3, pt-4, a footnote line, pb-2) with a bar for the title and one for the total. */
function SkeletonGroupHeader() {
  return (
    <div className="flex h-[calc(1rem+1.1375rem+0.5rem)] items-end justify-between px-3 pb-2" aria-hidden="true">
      <Skeleton className="h-3 w-24" />
      <Skeleton className="h-3 w-14" />
    </div>
  );
}

/**
 * List rows while loading, shaped like the real `ListRow`s (states.md section 2): a circle for the token, two text
 * bars and the amount. `groups` is rows per group (a header, then its rows), for a grouped list like Transactions;
 * without it, `count` plain rows.
 */
export function SkeletonRows({ count = 5, groups, label, className }: { count?: number; groups?: number[]; label: string; className?: string }) {
  return (
    <div aria-busy="true" className={cn("flex flex-col", className)}>
      <span className="sr-only" role="status">
        {label}
      </span>
      {groups
        ? groups.map((rows, g) => (
            <div key={g}>
              <SkeletonGroupHeader />
              {Array.from({ length: rows }, (_, i) => (
                <SkeletonRow key={i} />
              ))}
            </div>
          ))
        : Array.from({ length: count }, (_, i) => <SkeletonRow key={i} />)}
    </div>
  );
}
