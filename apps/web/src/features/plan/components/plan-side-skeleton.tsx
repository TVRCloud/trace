import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Card } from "@/components/layout/card";
import { Skeleton } from "@/components/ui/skeleton";

/** The bills and pay cards while the month loads: a title bar and three rows each. */
export function PlanSideSkeleton() {
  return (
    <>
      {["Loading bills", "Loading where your pay goes"].map((label) => (
        <Card key={label} as="div">
          <Skeleton className="h-5 w-[50%]" />
          <SkeletonRows count={3} label={label} className="-mx-3" />
        </Card>
      ))}
    </>
  );
}
