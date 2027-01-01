import { HeroSurface } from "@/components/brand/hero-surface";
import { Skeleton } from "@/components/ui/skeleton";
import { PLAN_HERO_CLASS, PLAN_HERO_GRID } from "../utils/plan-hero";

/** The Plan hero while loading, in its shape: caption, figure, sentence and button on one side, the sum's lines on the other. */
export function PlanHeroSkeleton({ label }: { label: string }) {
  return (
    <HeroSurface tone="plan" aria-busy="true" className={PLAN_HERO_CLASS}>
      <span className="sr-only" role="status">
        {label}
      </span>
      <div aria-hidden="true" className={PLAN_HERO_GRID}>
        <div className="flex flex-col gap-3">
          <Skeleton className="h-4 w-[45%] bg-card2" />
          <Skeleton className="h-[clamp(3rem,5vw,4.5rem)] w-[min(60%,16rem)] bg-card2" />
          <Skeleton className="h-4 w-[80%] bg-card2" />
          <Skeleton className="mt-auto h-11 w-40 rounded-full bg-card2" />
        </div>
        <div className="flex flex-col">
          <Skeleton className="h-3 w-[35%] bg-card2" />
          {[0, 1, 2, 3, 4, 5].map((i) => (
            <div key={i} className="flex justify-between gap-3 border-b border-hero-line py-2.5">
              <Skeleton className="h-4 w-[40%] bg-card2" />
              <Skeleton className="h-4 w-16 bg-card2" />
            </div>
          ))}
          <Skeleton className="mt-4 h-4 w-24 bg-card2" />
        </div>
      </div>
    </HeroSurface>
  );
}
