import { Skeleton } from "@/components/ui/skeleton";

/** The receipt while it loads (states.md section 2): the hero's token, title and figure, the account row and the lines. */
export function ReceiptSkeleton() {
  return (
    <div aria-busy="true" className="flex flex-col gap-5">
      <span className="sr-only" role="status">
        Loading the transaction
      </span>
      <div aria-hidden="true" className="flex flex-col gap-5">
        <div className="rounded-xl bg-card2 p-5 sm:p-6">
          <div className="flex items-center gap-3">
            <Skeleton className="size-10 rounded-full" />
            <div className="flex flex-1 flex-col gap-2">
              <Skeleton className="h-4 w-[45%]" />
              <Skeleton className="h-3 w-[25%]" />
            </div>
          </div>
          <Skeleton className="mt-6 h-3.5 w-[20%]" />
          <Skeleton className="mt-2 h-10 w-[60%]" />
          <Skeleton className="mt-3 h-3 w-[35%]" />
        </div>
        <Skeleton className="h-15 rounded-lg" />
        <div className="flex flex-col gap-4">
          {[70, 55, 40].map((w) => (
            <Skeleton key={w} className="h-3.5" style={{ width: `${w}%` }} />
          ))}
        </div>
      </div>
    </div>
  );
}
