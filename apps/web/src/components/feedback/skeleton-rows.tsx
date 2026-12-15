import { Skeleton } from "@/components/ui/skeleton";
import { DAY_RAIL, DENSE_COLUMNS, WIDE_COLUMNS } from "@/components/layout/list-row-columns";
import { cn } from "@/lib/utils";

function SkeletonRow({ cells, dense, endGutter }: { cells: 0 | 1 | 2 | 3; dense: boolean; endGutter?: string }) {
  // The same box as `ListRow`: a size-10 circle, min-h-15, the same gaps and padding, so a list never shifts. With
  // `cells` it has the ledger columns of a wide list (the card is the `@container`), and the amount ends the fixed column.
  return (
    <div className={cn("grid min-h-15 grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-x-3.5 px-3 py-2.5", cells > 0 && (dense ? DENSE_COLUMNS : WIDE_COLUMNS)[cells as 1 | 2 | 3], endGutter)} aria-hidden="true">
      <Skeleton className="size-10 rounded-full" />
      <div className="flex min-w-0 flex-col gap-2">
        <Skeleton className="h-3.5 w-[45%]" />
        <Skeleton className={cn("h-3 w-[30%]", cells > 0 && "@3xl:hidden")} />
      </div>
      {Array.from({ length: cells }, (_, i) => (
        <Skeleton key={i} className="hidden h-3.5 w-[60%] @3xl:block" />
      ))}
      <Skeleton className={cn("h-4 w-16 sm:w-20", cells > 0 && "@3xl:justify-self-end")} />
    </div>
  );
}

/** The `ListGroupHeader`'s box (px-3, pt-4, a footnote line, pb-2) with a bar for the title and one for the total. */
function SkeletonGroupHeader({ endGutter, rail }: { endGutter?: string; rail: boolean }) {
  return (
    <div className={cn("flex h-[calc(1rem+1.1375rem+0.5rem)] items-end justify-between px-3 pb-2", rail && "@3xl:h-auto @3xl:flex-col @3xl:items-start @3xl:justify-start @3xl:gap-2 @3xl:self-start @3xl:pt-5", endGutter)} aria-hidden="true">
      <Skeleton className="h-3 w-24" />
      <Skeleton className="h-3 w-14" />
    </div>
  );
}

/**
 * List rows while loading, shaped like the real `ListRow`s (states.md section 2): a circle for the token, two text
 * bars and the amount. `groups` is rows per group (a header, then its rows), for a grouped list like Transactions;
 * without it, `count` plain rows. `rail` and `dense` match `ListGroupHeader rail` and `ListRow dense`: on a wide list the day is a column beside its rows. `cells` (0 to 3) is the ledger columns of the rows it stands for. `endGutter` is the
 * end padding class (`@3xl:pr-40`) of rows and headers that reserve a `trailingWidth` slot.
 */
export function SkeletonRows({ count = 5, groups, cells = 0, dense = false, rail = false, endGutter, label, className }: { count?: number; groups?: number[]; cells?: 0 | 1 | 2 | 3; dense?: boolean; rail?: boolean; endGutter?: string; label: string; className?: string }) {
  return (
    <div aria-busy="true" className={cn("flex flex-col", className)}>
      <span className="sr-only" role="status">
        {label}
      </span>
      {groups
        ? groups.map((rows, g) => (
            <div key={g} className={cn(rail && DAY_RAIL, rail && "@3xl:grid")}>
              <SkeletonGroupHeader endGutter={endGutter} rail={rail} />
              <div>
                {Array.from({ length: rows }, (_, i) => (
                  <SkeletonRow key={i} cells={cells} dense={dense} endGutter={endGutter} />
                ))}
              </div>
            </div>
          ))
        : Array.from({ length: count }, (_, i) => <SkeletonRow key={i} cells={cells} dense={dense} endGutter={endGutter} />)}
    </div>
  );
}
