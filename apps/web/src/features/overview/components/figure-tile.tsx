import { Link, type LinkProps } from "@tanstack/react-router";
import type { LucideIcon } from "lucide-react";
import type { ReactNode } from "react";
import { IconTile, Panel } from "@/components/layout/panel";
import { Skeleton } from "@/components/ui/skeleton";
import { TextLink } from "@/components/ui/text-link";

/**
 * One small tile of the 2 by 2 (Home redesign): an icon tile and a chip at the top, the label, the figure in Bricolage
 * and a note at the foot. `figure` is already formatted and masked. `loading` is the same box in bone; `error` says
 * so with Retry (never a zero for a missing number). With `to`, the whole tile is a link.
 */
export function FigureTile({ icon: Icon, label, figure, note, chip, to, loading, error, retrying }: { icon: LucideIcon; label: string; figure: string; note: string; chip?: ReactNode; to?: LinkProps["to"]; loading?: boolean; error?: () => void; retrying?: boolean }) {
  const body = (
    <>
      <span className="flex items-start justify-between gap-2">
        <IconTile>
          <Icon strokeWidth={2} />
        </IconTile>
        {loading ? <Skeleton className="h-5 w-10" /> : chip}
      </span>
      <span className="min-w-0">
        <span className="block text-caption2 font-semibold text-ink2">{loading ? <Skeleton className="h-4 w-[60%]" /> : label}</span>
        {loading ? (
          <Skeleton className="mt-1 h-7 w-[70%]" />
        ) : (
          <span className="tabular block truncate font-display text-title3 font-extrabold text-ink">{error ? "—" : figure}</span>
        )}
        <span className="block min-h-4 text-caption2 text-ink2">{loading ? <Skeleton className="mt-1 h-3 w-[50%]" /> : error ? "Couldn't load" : note}</span>
      </span>
    </>
  );
  const frame = "flex flex-col justify-between gap-3.5 p-4";
  if (error) {
    return (
      <Panel as="div" role="alert" className={frame}>
        {body}
        <TextLink onClick={error} disabled={retrying} size="footnote" className="w-fit">
          Retry
        </TextLink>
      </Panel>
    );
  }
  if (loading) {
    return (
      <Panel as="div" aria-busy="true" className={frame}>
        <span className="sr-only" role="status">
          Loading {label}
        </span>
        {body}
      </Panel>
    );
  }
  return (
    <Panel as="div" className={frame}>
      {to ? (
        <Link to={to} aria-label={`${label}: ${figure}. ${note}`} className="flex min-h-full flex-col justify-between gap-3.5 rounded-panel outline-none focus-visible:ring-3 focus-visible:ring-ring/40 -m-4 p-4">
          {body}
        </Link>
      ) : (
        body
      )}
    </Panel>
  );
}
