import { SkeletonCard } from "@/components/feedback/skeleton-card";
import { Skeleton } from "@/components/ui/skeleton";

const HEIGHTS = ["h-[40%]", "h-[65%]", "h-[55%]", "h-[80%]", "h-[60%]", "h-[70%]"];

/** The page while it loads: a chart of six bars, a summary line, then the table and payees in their cards. */
export function TrendsSkeleton() {
  return (
    <div className="flex flex-col gap-4">
      <section aria-busy="true" className="flex flex-col gap-4 rounded-xl bg-card p-5 ring-1 ring-line2">
        <span className="sr-only" role="status">
          Loading your trends
        </span>
        <div aria-hidden="true" className="flex h-[clamp(10rem,32vw,16rem)] items-end gap-[4%] px-[3%]">
          {HEIGHTS.map((h, i) => (
            <Skeleton key={i} className={`w-full ${h}`} />
          ))}
        </div>
        <Skeleton className="h-3.5 w-[70%]" />
      </section>
      <div className="grid grid-cols-1 gap-4 lg:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]">
        <SkeletonCard lines={5} />
        <SkeletonCard lines={5} />
      </div>
    </div>
  );
}
