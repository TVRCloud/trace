import { PanelSkeleton, TitleBone } from "@/components/layout/panel-state";
import { Skeleton } from "@/components/ui/skeleton";

/** The net worth panel while Home loads: the title, the figure and trend, the buttons and three account tiles, at the real heights. */
export function NetWorthSkeleton() {
  return (
    <PanelSkeleton label="Loading your net worth" className="@3xl:col-span-2 @6xl:col-span-1">
      <TitleBone className="w-[30%]" />
      <div className="flex items-end justify-between gap-3">
        <Skeleton className="h-11 w-[55%]" />
        <Skeleton className="h-14 w-[9.5rem]" />
      </div>
      <Skeleton className="h-6 w-[45%]" />
      <div className="flex flex-wrap gap-2">
        {[0, 1, 2].map((i) => (
          <Skeleton key={i} className="h-10 w-28 rounded-control" />
        ))}
      </div>
      <div className="grid grid-cols-[repeat(auto-fit,minmax(min(100%,9rem),1fr))] gap-2.5">
        {[0, 1, 2].map((i) => (
          <Skeleton key={i} className="h-[4.25rem] rounded-well" />
        ))}
      </div>
    </PanelSkeleton>
  );
}
