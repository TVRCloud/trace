import { Card } from "@/components/layout/card";
import { Skeleton } from "@/components/ui/skeleton";

/** The Bills list while it loads, in its shape: the four tiles, then a panel of rows. */
export function BillsSkeleton() {
  return (
    <div aria-busy="true" className="flex flex-col gap-4.5">
      <span className="sr-only" role="status">
        Loading your bills
      </span>
      <div aria-hidden="true" className="grid grid-cols-2 gap-3 sm:grid-cols-[repeat(auto-fit,minmax(min(100%,12rem),1fr))] sm:gap-4.5">
        {[0, 1, 2, 3].map((i) => (
          <Card as="div" padding="none" key={i} className="flex flex-col gap-2 p-3.5 sm:p-5">
            <Skeleton className="h-3 w-[40%]" />
            <Skeleton className="h-6 w-[60%]" />
            <Skeleton className="h-3 w-[50%]" />
          </Card>
        ))}
      </div>
      <Card as="div" padding="list" aria-hidden="true" className="flex flex-col">
        {[0, 1, 2, 3, 4].map((i) => (
          <div key={i} className="flex min-h-15 items-center gap-3 px-3 py-2">
            <Skeleton className="size-10 shrink-0 rounded-full" />
            <div className="flex min-w-0 flex-1 flex-col gap-2">
              <Skeleton className="h-3.5 w-[45%]" />
              <Skeleton className="h-3 w-[30%]" />
            </div>
            <Skeleton className="h-4 w-[18%] max-w-24 shrink-0" />
          </div>
        ))}
      </Card>
    </div>
  );
}
