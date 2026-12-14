import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";

/** "Needs you" while loading: its title and two rows, the same `ListRow` box and gaps as the loaded card. */
export function NeedsYouSkeleton() {
  return (
    <Card aria-busy="true" aria-labelledby="home-needs" className="shrink-0">
      <CardHeader id="home-needs" title="Needs you" />
      <SkeletonRows count={2} label="Loading what needs you" className="-mx-3 gap-2.5" />
    </Card>
  );
}
