import type { ReactNode } from "react";
import { CardError } from "@/components/feedback/card-error";
import { Skeleton } from "@/components/ui/skeleton";
import { cn } from "@/lib/utils";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";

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
    <Card aria-labelledby={id} className={cn("content-start", className)}>
      <CardHeader
        id={id}
        title={title}
        meta={
          figure ? (
            <>
              <span className="tabular font-display text-title3 text-ink">{figure}</span> {note}
            </>
          ) : undefined
        }
      />
      {loading ? (
        <div aria-busy="true">
          <span className="sr-only" role="status">
            Loading {title}
          </span>
          <Skeleton className="h-[calc(clamp(9rem,16vw,11rem)+1.75rem)] w-full" aria-hidden="true" />
        </div>
      ) : error ? (
        <CardError error={error} what={`load ${title.toLowerCase()}`} onRetry={onRetry} />
      ) : (
        children
      )}
    </Card>
  );
}
