import { HeroSurface } from "@/components/brand/hero-surface";
import { Skeleton } from "@/components/ui/skeleton";
import { HERO_CLASS } from "./left-today-hero";

/** The Home hero while loading, in its shape: label, the big figure, the track and the month line. */
export function HomeHeroSkeleton({ label }: { label: string }) {
  return (
    <HeroSurface tone="home" aria-busy="true" className={HERO_CLASS}>
      <span className="sr-only" role="status">
        {label}
      </span>
      <div aria-hidden="true" className="flex flex-1 flex-col gap-4">
        <Skeleton className="h-3.5 w-[30%] bg-card2" />
        <Skeleton className="h-[clamp(3rem,5vw,4.5rem)] w-[min(60%,16rem)] bg-card2" />
        <div className="max-w-[22rem]">
          <Skeleton className="h-2.5 w-full rounded-full bg-card2" />
          <div className="mt-3 flex justify-between">
            <Skeleton className="h-3.5 w-[45%] bg-card2" />
            <Skeleton className="h-3.5 w-[20%] bg-card2" />
          </div>
        </div>
        <Skeleton className="mt-auto h-4 w-[40%] max-w-[12rem] bg-card2" />
      </div>
    </HeroSurface>
  );
}
