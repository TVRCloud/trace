import { HeroSurface } from "@/components/brand/hero-surface";
import { Skeleton } from "@/components/ui/skeleton";
import { PLAN_HERO_CLASS } from "../utils/plan-hero";

/** The Plan hero while loading, in its shape: the figure on one side, three bars on the other, the figures strip below. */
export function PlanHeroSkeleton({ label }: { label: string }) {
  return (
    <HeroSurface tone="plan" aria-busy="true" className={PLAN_HERO_CLASS}>
      <span className="sr-only" role="status">
        {label}
      </span>
      <div aria-hidden="true" className="grid gap-x-12 gap-y-6 grid-cols-1 lg:grid-cols-[minmax(0,5fr)_minmax(0,6fr)]">
        <div className="flex flex-col gap-3">
          <Skeleton className="h-3.5 w-[30%] bg-card2" />
          <Skeleton className="h-[clamp(3rem,5vw,4.5rem)] w-[min(60%,16rem)] bg-card2" />
          <Skeleton className="h-3.5 w-[45%] bg-card2" />
        </div>
        <div className="flex flex-col gap-4">
          {[0, 1, 2].map((i) => (
            <div key={i} className="flex flex-col gap-2">
              <Skeleton className="h-3.5 w-[35%] bg-card2" />
              <Skeleton className="h-2.5 w-full rounded-full bg-card2" />
            </div>
          ))}
        </div>
      </div>
      <div aria-hidden="true" className="grid grid-cols-2 gap-4 border-t border-hero-line pt-4 sm:grid-cols-4">
        {[0, 1, 2, 3].map((i) => (
          <Skeleton key={i} className="h-9 w-full bg-card2" />
        ))}
      </div>
    </HeroSurface>
  );
}
