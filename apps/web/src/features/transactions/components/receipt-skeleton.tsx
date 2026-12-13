import { Skeleton } from "@/components/ui/skeleton";

/** The receipt while it loads (states.md section 2): the centred hero (token, title, figure, date) and the four grouped rows. */
export function ReceiptSkeleton() {
  return (
    <div aria-busy="true" className="flex flex-col gap-5">
      <span className="sr-only" role="status">
        Loading the transaction
      </span>
      <div aria-hidden="true" className="flex flex-col gap-5">
        <div className="flex flex-col items-center gap-2">
          <Skeleton className="mb-1 size-12 rounded-full" />
          <Skeleton className="h-4 w-[35%]" />
          <Skeleton className="h-10 w-[50%]" />
          <Skeleton className="h-3 w-[40%]" />
        </div>
        <div className="divide-y divide-line2 overflow-hidden rounded-lg bg-card2">
          {[40, 55, 30, 45].map((w) => (
            <div key={w} className="flex h-12 items-center gap-3 pl-4">
              <Skeleton className="h-3.5 w-[5.25rem]" />
              <Skeleton className="h-3.5" style={{ width: `${w}%` }} />
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}
