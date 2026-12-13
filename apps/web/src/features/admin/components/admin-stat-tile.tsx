import { Link, type LinkProps } from "@tanstack/react-router";
import { type LucideIcon, RotateCw } from "lucide-react";
import { Skeleton } from "@/components/ui/skeleton";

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
  loading,
  failed,
  onRetry,
}: {
  icon: LucideIcon;
  label: string;
  value: string;
  note: string;
  to: LinkProps["to"];
  loading: boolean;
  failed: boolean;
  onRetry: () => void;
}) {
  return (
    <div className="relative grid min-w-0 gap-1 rounded-xl bg-card p-4 ring-1 ring-line2 transition-colors focus-within:ring-3 focus-within:ring-ring/40 hover:bg-card2/60">
      <p className="flex items-center gap-2 text-footnote text-ink2">
        <Icon className="size-4" aria-hidden="true" />
        {label}
      </p>
      {loading ? (
        <>
          <Skeleton className="my-1 h-8 w-1/3" aria-hidden="true" />
          <span className="sr-only" role="status">
            Loading {label}
          </span>
        </>
      ) : failed ? (
        <button type="button" onClick={onRetry} className="relative z-10 flex w-fit items-center gap-1.5 rounded-sm py-1 text-footnote font-semibold text-link outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
          <RotateCw className="size-3.5" aria-hidden="true" /> Couldn't load. Retry
        </button>
      ) : (
        <p className="tabular text-title1">{value}</p>
      )}
      <Link to={to} className="text-footnote text-ink2 outline-none after:absolute after:inset-0 after:rounded-xl focus-visible:underline">
        {note}
      </Link>
    </div>
  );
}
