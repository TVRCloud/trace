import { Skeleton } from "@/components/ui/skeleton";
import { Card } from "@/components/layout/card";
import { StatStrip } from "@/components/layout/stat-strip";
import { StatTile } from "@/components/layout/stat-tile";

/** Shaped like the Credit cards page: three summary tiles, then a card row (a card-shaped block beside its detail lines and a usage bar). */
export function CardsSkeleton() {
  return (
    <div className="flex flex-col gap-4.5" role="status" aria-label="Loading your cards">
      <StatStrip phoneCols={3} aria-hidden="true">
        {["Owed on cards", "Credit available", "Total limit"].map((label) => (
          <StatTile key={label} label={label} value="" state="loading" density="compact" />
        ))}
      </StatStrip>
      <Card as="div" className="gap-4 lg:flex-row lg:items-center lg:gap-6" aria-hidden="true">
        <Skeleton className="aspect-[1.586] w-full max-w-sm shrink-0 rounded-lg lg:w-[clamp(16rem,32%,22rem)]" />
        <div className="flex min-w-0 flex-1 flex-col gap-3">
          <Skeleton className="h-4 w-full" />
          <Skeleton className="h-4 w-full" />
          <Skeleton className="h-4 w-full" />
          <Skeleton className="mt-2 h-1.5 w-full rounded-full" />
          <Skeleton className="h-3.5 w-3/5" />
        </div>
      </Card>
    </div>
  );
}
