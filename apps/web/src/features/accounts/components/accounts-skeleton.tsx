import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Card } from "@/components/layout/card";
import { StatStrip } from "@/components/layout/stat-strip";
import { StatTile } from "@/components/layout/stat-tile";
import { Skeleton } from "@/components/ui/skeleton";
import { SUMMARY_GRID } from "../utils/summary-grid";

const TILES = ["Money you have", "Owed on cards", "Credit available"];

/** Shaped like the page: the net worth card and three tiles, then a panel of account rows (states.md: skeletons, not spinners). */
export function AccountsSkeleton() {
  return (
    <div className="flex flex-col gap-4.5">
      <div className="grid grid-cols-1 gap-4.5 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]" aria-hidden="true">
        <Card as="div" className="min-h-48 gap-1.5">
          <p className="text-footnote text-ink2">Net worth</p>
          <Skeleton className="h-9 w-[40%]" />
          <Skeleton className="h-3.5 w-[30%]" />
          <Skeleton className="mt-3 h-20 w-full" />
        </Card>
        <StatStrip className={SUMMARY_GRID}>
          {TILES.map((label) => (
            <StatTile key={label} label={label} value="" state="loading" density="compact" />
          ))}
        </StatStrip>
      </div>
      <Card padding="list">
        <SkeletonRows count={5} cells={1} label="Loading accounts" />
      </Card>
    </div>
  );
}
