import { HeroSurface } from "@/components/brand/hero-surface";
import { Skeleton } from "@/components/ui/skeleton";
import { cn } from "@/lib/utils";

/** The hero card while loading: its caption, the big figure, a line under it and the bars area. */
export function SkeletonHero({ label, className, tone }: { label: string; className?: string; tone?: "neutral" | "home" | "plan" }) {
  return (
    <HeroSurface tone={tone} aria-busy="true" className={cn("p-6", className)}>
      <span className="sr-only" role="status">
        {label}
      </span>
      <div aria-hidden="true" className="flex flex-col">
        <Skeleton className="h-3.5 w-[35%] bg-card2" />
        <Skeleton className="mt-3 h-11 w-[55%] bg-card2" />
        <Skeleton className="mt-3 h-3.5 w-[45%] bg-card2" />
        <Skeleton className="mt-6 h-28 w-full bg-card2" />
      </div>
    </HeroSurface>
  );
}
