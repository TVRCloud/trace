import { Skeleton } from "@/components/ui/skeleton";
import { cn } from "@/lib/utils";

/** A card while loading: a title bar and `lines` of content, in the card's own frame. */
/** `label` is announced once; leave it out for the second card of a group so the status isn't repeated. */
export function SkeletonCard({ label, lines = 3, className }: { label?: string; lines?: number; className?: string }) {
  return (
    <section aria-busy="true" className={cn("rounded-xl bg-card p-5 ring-1 ring-line2", className)}>
      {label ? (
        <span className="sr-only" role="status">
          {label}
        </span>
      ) : null}
      <div aria-hidden="true" className="flex flex-col gap-3">
        <Skeleton className="h-4 w-[40%]" />
        {Array.from({ length: lines }, (_, i) => (
          <Skeleton key={i} className={cn("h-3.5", i % 2 ? "w-[60%]" : "w-[85%]")} />
        ))}
      </div>
    </section>
  );
}
