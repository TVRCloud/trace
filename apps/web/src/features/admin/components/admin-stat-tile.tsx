import { Link, type LinkProps } from "@tanstack/react-router";
import { type LucideIcon, RotateCw } from "lucide-react";
import { Card } from "@/components/layout/card";
import { Skeleton } from "@/components/ui/skeleton";
import { TextLink } from "@/components/ui/text-link";
import { cn } from "@/lib/utils";

/**
 * One real figure and what it counts, linking to where it comes from. Loading is a bar the size of the figure; a
 * failure says so in the tile with Retry, never a zero standing in for a missing number.
 */
export function AdminStatTile({
  icon: Icon,
  label,
  value,
  note,
  to,
  search,
  loading,
  failed,
  onRetry,
}: {
  icon: LucideIcon;
  label: string;
  value: string;
  note: string;
  /** Where the figure comes from; left out, the tile is just a figure. */
  to?: LinkProps["to"];
  /** Search for the link (the Messages tab to open). */
  search?: { tab: "queue" };
  loading: boolean;
  failed: boolean;
  onRetry: () => void;
}) {
  return (
    <Card as="div" className={cn("relative grid content-start gap-1.5", to && "transition-colors focus-within:ring-3 focus-within:ring-ring/40 hover:bg-card2/60")}>
      <p className="flex items-center gap-2 text-footnote text-ink2">
        <Icon className="size-4" aria-hidden="true" />
        {label}
      </p>
      {loading ? (
        <>
          <Skeleton className="my-1 h-9 w-1/3" aria-hidden="true" />
          <span className="sr-only" role="status">
            Loading {label}
          </span>
        </>
      ) : failed ? (
        <TextLink onClick={onRetry} size="footnote" icon={<RotateCw aria-hidden="true" />} className="relative z-10 w-fit py-1">
          Couldn't load. Retry
        </TextLink>
      ) : (
        <p className="tabular font-display text-title1">{value}</p>
      )}
      {to ? (
        <Link to={to} {...(search ? { search } : {})} className="text-footnote text-ink2 outline-none after:absolute after:inset-0 after:rounded-lg focus-visible:underline">
          {note}
        </Link>
      ) : (
        <p className="text-footnote text-ink2">{note}</p>
      )}
    </Card>
  );
}
