import { Skeleton } from "@/components/ui/skeleton";

/** "Needs you" while loading: its title and two rows, in their shape. */
export function NeedsYouSkeleton() {
  return (
    <section aria-busy="true" aria-labelledby="home-needs" className="flex flex-col gap-3.5 rounded-lg bg-card p-5 ring-1 ring-line2">
      <h2 id="home-needs" className="text-headline">
        Needs you
      </h2>
      <span className="sr-only" role="status">
        Loading what needs you
      </span>
      <div aria-hidden="true" className="flex flex-col gap-2.5">
        <Skeleton className="h-[3.75rem] rounded-md" />
        <Skeleton className="h-[3.75rem] rounded-md" />
      </div>
    </section>
  );
}
