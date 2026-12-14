import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { Skeleton } from "@/components/ui/skeleton";

/** "Needs you" while loading: its title and two rows, in their shape. */
export function NeedsYouSkeleton() {
  return (
    <Card aria-busy="true" aria-labelledby="home-needs">
      <CardHeader id="home-needs" title="Needs you" />
      <span className="sr-only" role="status">
        Loading what needs you
      </span>
      <div aria-hidden="true" className="flex flex-col gap-2.5">
        <Skeleton className="h-[3.75rem] rounded-md" />
        <Skeleton className="h-[3.75rem] rounded-md" />
      </div>
    </Card>
  );
}
