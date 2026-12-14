import { Card } from "@/components/layout/card";
import { Skeleton } from "@/components/ui/skeleton";

/** The list while it loads, shaped like the real one: a day header, then rows with a token, two bars and an amount. */
export function ListSkeleton({ label }: { label: string }) {
  return (
    <Card as="div" padding="list" aria-busy="true" className="px-5 pb-3">
      <span className="sr-only" role="status">
        {label}
      </span>
      <div aria-hidden="true">
        {[4, 3].map((rows, d) => (
          <div key={d}>
            <div className="flex items-baseline justify-between border-b border-line2 pt-4 pb-2">
              <Skeleton className="h-3 w-24" />
              <Skeleton className="h-3 w-14" />
            </div>
            {Array.from({ length: rows }, (_, i) => (
              <div key={i} className="flex min-h-15 items-center gap-3.5 py-2.5">
                <Skeleton className="size-9 shrink-0 rounded-full" />
                <div className="flex min-w-0 flex-1 flex-col gap-2">
                  <Skeleton className="h-3.5 w-[40%]" />
                  <Skeleton className="h-3 w-[55%]" />
                </div>
                <Skeleton className="h-4 w-[16%] max-w-20 shrink-0" />
              </div>
            ))}
          </div>
        ))}
      </div>
    </Card>
  );
}
