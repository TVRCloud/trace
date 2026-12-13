import { HeroSurface } from "@/components/brand/hero-surface";
import { Skeleton } from "@/components/ui/skeleton";

/** The Home hero while loading, in its shape: label, figure with its "of", the track, the month line and the week footer. */
export function HomeHeroSkeleton({ label }: { label: string }) {
  return (
    <HeroSurface tone="home" aria-busy="true" className="p-6">
      <span className="sr-only" role="status">
        {label}
      </span>
      <div aria-hidden="true" className="flex flex-col">
        <Skeleton className="h-3.5 w-[35%] bg-card2" />
        <Skeleton className="mt-3 h-11 w-[55%] bg-card2" />
        <Skeleton className="mt-6 h-2 w-full rounded-full bg-card2" />
        <div className="mt-5 flex justify-between">
          <Skeleton className="h-3.5 w-[40%] bg-card2" />
          <Skeleton className="h-3.5 w-[20%] bg-card2" />
        </div>
        <div className="mt-4 flex justify-between border-t border-hero-line pt-3.5">
          <Skeleton className="h-3.5 w-[30%] bg-card2" />
          <Skeleton className="h-3.5 w-[35%] bg-card2" />
        </div>
      </div>
    </HeroSurface>
  );
}
