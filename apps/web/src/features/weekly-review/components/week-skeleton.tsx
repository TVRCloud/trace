import { HeroSurface } from "@/components/brand/hero-surface";
import { Skeleton } from "@/components/ui/skeleton";

/** The recap while it loads, in its shape: the hero (figure and category bars), then a row of detail cards. */
export function WeekSkeleton() {
  return (
    <div className="flex flex-col gap-4.5">
      <HeroSurface aria-busy="true" className="grid grid-cols-1 gap-x-12 gap-y-6 rounded-lg p-[clamp(1.25rem,2.5vw,1.875rem)] lg:grid-cols-[minmax(0,5fr)_minmax(0,6fr)]">
        <span className="sr-only" role="status">
          Loading your weekly recap
        </span>
        <div aria-hidden="true" className="flex flex-col gap-3">
          <Skeleton className="h-3.5 w-[30%] bg-card2" />
          <Skeleton className="h-[clamp(3rem,5vw,4.5rem)] w-[min(60%,16rem)] bg-card2" />
          <Skeleton className="h-3.5 w-[50%] bg-card2" />
        </div>
        <div aria-hidden="true" className="flex flex-col gap-3">
          {[0, 1, 2].map((i) => (
            <Skeleton key={i} className="h-9 w-full bg-card2" />
          ))}
        </div>
      </HeroSurface>
      <div aria-hidden="true" className="grid grid-cols-[repeat(auto-fit,minmax(min(100%,22rem),1fr))] gap-4.5">
        {[0, 1].map((i) => (
          <section key={i} className="flex flex-col gap-3 rounded-lg bg-card p-5 ring-1 ring-line2">
            <Skeleton className="h-4 w-[40%]" />
            <Skeleton className="h-3.5 w-[85%]" />
            <Skeleton className="h-3.5 w-[60%]" />
          </section>
        ))}
      </div>
    </div>
  );
}
