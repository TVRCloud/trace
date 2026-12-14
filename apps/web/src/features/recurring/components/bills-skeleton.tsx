import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Card } from "@/components/layout/card";
import { Skeleton } from "@/components/ui/skeleton";

/** The Bills list while it loads, in its shape: the four tiles, then a panel of rows. */
export function BillsSkeleton() {
  return (
    <div aria-busy="true" className="flex flex-col gap-4.5">
      <div aria-hidden="true" className="grid grid-cols-2 gap-3 sm:grid-cols-[repeat(auto-fit,minmax(min(100%,12rem),1fr))] sm:gap-4.5">
        {[0, 1, 2, 3].map((i) => (
          <Card as="div" padding="none" key={i} className="flex flex-col gap-2 p-3.5 sm:p-5">
            <Skeleton className="h-3 w-[40%]" />
            <Skeleton className="h-6 w-[60%]" />
            <Skeleton className="h-3 w-[50%]" />
          </Card>
        ))}
      </div>
      <Card as="div" padding="list">
        <SkeletonRows count={5} label="Loading your bills" />
      </Card>
    </div>
  );
}
