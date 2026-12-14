import { Skeleton } from "@/components/ui/skeleton";

const HEIGHTS = ["h-[40%]", "h-[65%]", "h-[55%]", "h-[80%]", "h-[60%]", "h-[70%]"];

/** The page while it loads, in its shape: the chart panel (six bars) beside the payees, then the category table. */
export function TrendsSkeleton() {
  return (
    <div className="flex flex-col gap-4.5">
      <div className="grid grid-cols-1 gap-4.5 lg:grid-cols-12">
        <section aria-busy="true" className="flex flex-col gap-4 rounded-lg bg-card p-5 ring-1 ring-line2 lg:col-span-8">
          <span className="sr-only" role="status">
            Loading your trends
          </span>
          <div aria-hidden="true" className="flex flex-col gap-4">
            <Skeleton className="h-4 w-[30%]" />
            <div className="flex h-[clamp(13rem,26vw,22rem)] items-end gap-[4%] px-[3%]">
              {HEIGHTS.map((h, i) => (
                <Skeleton key={i} className={`w-full ${h}`} />
              ))}
            </div>
            <Skeleton className="h-3.5 w-[60%]" />
          </div>
        </section>
        <section aria-hidden="true" className="flex flex-col gap-3 rounded-lg bg-card p-5 ring-1 ring-line2 lg:col-span-4">
          <Skeleton className="h-4 w-[40%]" />
          {[0, 1, 2, 3, 4].map((i) => (
            <Skeleton key={i} className="h-10 w-full" />
          ))}
        </section>
      </div>
      <section aria-hidden="true" className="flex flex-col gap-3 rounded-lg bg-card p-5 ring-1 ring-line2">
        <Skeleton className="h-4 w-[20%]" />
        {[0, 1, 2, 3].map((i) => (
          <Skeleton key={i} className="h-9 w-full" />
        ))}
      </section>
    </div>
  );
}
