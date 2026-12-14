import { Skeleton } from "@/components/ui/skeleton";
import { SUMMARY_TILE, summaryColumns } from "../utils/summary-styles";
import { cn } from "@/lib/utils";

const TILES = ["Money you have", "Owed on cards", "Credit available"];

/** The summary while accounts load, in its shape: the net worth card, and three tiles with a figure and a note. */
export function AccountsSummarySkeleton() {
  return (
    <div className="grid grid-cols-1 gap-4.5 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]" aria-hidden="true">
      <div className={cn(SUMMARY_TILE, "min-h-48 justify-start")}>
        <p className="text-footnote text-ink2">Net worth</p>
        <Skeleton className="h-9 w-[40%]" />
        <Skeleton className="h-3.5 w-[30%]" />
        <Skeleton className="mt-3 h-20 w-full" />
      </div>
      <div className={cn("grid gap-2 sm:gap-4.5 lg:auto-rows-fr lg:grid-cols-1", summaryColumns(3))}>
        {TILES.map((label) => (
          <div key={label} className={SUMMARY_TILE}>
            <p className="text-footnote text-ink2">{label}</p>
            <Skeleton className="h-7 w-[70%] sm:h-9" />
            <Skeleton className="h-3 w-[50%]" />
          </div>
        ))}
      </div>
    </div>
  );
}
