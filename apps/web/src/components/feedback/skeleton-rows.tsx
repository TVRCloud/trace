import { Skeleton } from "@/components/ui/skeleton";
import { cn } from "@/lib/utils";

/**
 * List rows while loading, shaped like the real ones (states.md section 2): a
 * circle for the category token, two text bars, and the amount on the right.
 */
export function SkeletonRows({ count = 5, label, className }: { count?: number; label: string; className?: string }) {
  return (
    <div aria-busy="true" className={cn("flex flex-col", className)}>
      <span className="sr-only" role="status">
        {label}
      </span>
      {Array.from({ length: count }, (_, i) => (
        <div key={i} className="flex min-h-15 items-center gap-3 px-3 py-2" aria-hidden="true">
          <Skeleton className="size-10 shrink-0 rounded-full" />
          <div className="flex min-w-0 flex-1 flex-col gap-2">
            <Skeleton className="h-3.5 w-[45%]" />
            <Skeleton className="h-3 w-[30%]" />
          </div>
          <Skeleton className="h-4 w-[18%] max-w-24 shrink-0" />
        </div>
      ))}
    </div>
  );
}
