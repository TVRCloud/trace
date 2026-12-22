import { PanelSkeleton, TitleBone } from "@/components/layout/panel-state";
import { Skeleton } from "@/components/ui/skeleton";

/** The Spent this month panel while Home loads: the title, the figure, the chip, the chart and the buttons, at the real heights. */
export function SpentMonthSkeleton() {
  return (
    <PanelSkeleton label="Loading what you spent this month" className="@3xl:col-span-2 @min-[60rem]:col-span-1">
      <TitleBone className="w-[35%]" />
      <Skeleton className="h-11 w-[55%]" />
      <Skeleton className="h-6 w-[40%]" />
      <Skeleton className="h-[10.75rem] w-full rounded-well" />
      <div className="flex flex-wrap gap-2">
        {[0, 1, 2].map((i) => (
          <Skeleton key={i} className="h-10 w-28 rounded-control" />
        ))}
      </div>
    </PanelSkeleton>
  );
}
