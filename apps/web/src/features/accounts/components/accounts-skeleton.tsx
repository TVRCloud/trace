import { SkeletonHero } from "@/components/feedback/skeleton-hero";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";

/** Shaped like the page: the net worth hero on the left, account rows on the right (states.md: skeletons, not spinners). */
export function AccountsSkeleton() {
  return (
    <div className="grid grid-cols-1 gap-4 lg:grid-cols-[minmax(0,2fr)_minmax(0,3fr)]">
      <SkeletonHero label="Loading accounts" />
      <section className="rounded-xl bg-card p-2 ring-1 ring-line2">
        <SkeletonRows count={5} label="Loading accounts" />
      </section>
    </div>
  );
}
