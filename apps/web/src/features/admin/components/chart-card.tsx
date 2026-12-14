import type { ReactNode } from "react";
import { CardError } from "@/components/feedback/card-error";
import { Skeleton } from "@/components/ui/skeleton";
import { cn } from "@/lib/utils";
import { AdminCard } from "./admin-card";

/** A chart in a card: a title, the headline figure with what it counts, the chart; loading and failure keep the card's shape. */
export function ChartCard({
  title,
  figure,
  note,
  loading,
  error,
  onRetry,
  children,
  className,
}: {
  title: string;
  figure?: string;
  note?: string;
  loading: boolean;
  error: unknown;
  onRetry: () => void;
  children: ReactNode;
  className?: string;
}) {
  const id = `chart-${title.replace(/\W+/g, "-").toLowerCase()}`;
  return (
    <AdminCard aria-labelledby={id} className={cn("grid content-start gap-4 p-5", className)}>
      <div className="flex flex-wrap items-baseline justify-between gap-x-3">
        <h2 id={id} className="text-headline">
          {title}
        </h2>
        {figure ? (
          <p className="text-footnote text-ink2">
            <span className="tabular font-display text-title3 text-ink">{figure}</span> {note}
          </p>
        ) : null}
      </div>
      {loading ? (
        <div aria-busy="true">
          <span className="sr-only" role="status">
            Loading {title}
          </span>
          <Skeleton className="h-[clamp(11rem,24vw,17rem)] w-full" aria-hidden="true" />
        </div>
      ) : error ? (
        <CardError error={error} what={`load ${title.toLowerCase()}`} onRetry={onRetry} />
      ) : (
        children
      )}
    </AdminCard>
  );
}
