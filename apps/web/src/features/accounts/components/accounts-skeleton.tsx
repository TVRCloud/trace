import { Skeleton } from "@/components/ui/skeleton";

/** Shaped like the page: hero on the left, two lists on the right (states.md: skeletons, not spinners). */
export function AccountsSkeleton() {
  return (
    <div aria-busy="true" aria-label="Loading accounts" className="grid grid-cols-1 gap-4 lg:grid-cols-[minmax(0,2fr)_minmax(0,3fr)]">
      <Skeleton className="h-80 rounded-xl" />
      <div className="flex flex-col gap-4">
        <Skeleton className="h-48 rounded-xl" />
        <Skeleton className="h-32 rounded-xl" />
      </div>
    </div>
  );
}
