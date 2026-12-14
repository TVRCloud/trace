import { ArrowDown, ArrowUp, Minus } from "lucide-react";
import { Skeleton } from "@/components/ui/skeleton";
import { cn } from "@/lib/utils";
import type { Trend } from "../utils/stat-deltas";

const TILE = "flex flex-col gap-1.5 rounded-md bg-card p-5 ring-1 ring-line2";

/** A move the person wants (spending down, net worth up) reads in the income colour, the other way in the expense colour; the arrow and the words always say it too. */
function TrendLine({ trend, goodWhen }: { trend: Trend; goodWhen: "up" | "down" }) {
  const Icon = trend.direction === "up" ? ArrowUp : trend.direction === "down" ? ArrowDown : Minus;
  const tone = trend.direction === "flat" ? "text-ink2" : trend.direction === goodWhen ? "text-income" : "text-expense";
  return (
    <p className={cn("tabular flex items-center gap-1 text-footnote", tone)}>
      <Icon className="size-3.5 shrink-0" strokeWidth={2.4} aria-hidden="true" />
      <span className="min-w-0">{trend.text}</span>
    </p>
  );
}

/** One figure of the month: a small label, the figure in Bricolage, and one line under it (a trend, or a plain note). */
export function StatTile({ label, value, trend, goodWhen = "up", note }: { label: string; value: string; trend?: Trend; goodWhen?: "up" | "down"; note?: string }) {
  return (
    <div className={TILE}>
      <p className="text-footnote text-ink2">{label}</p>
      <p className="tabular font-display text-title1">{value}</p>
      {trend ? <TrendLine trend={trend} goodWhen={goodWhen} /> : note ? <p className="tabular text-footnote text-ink2">{note}</p> : null}
    </div>
  );
}

/** A tile whose figure is still loading, in its shape. */
export function StatTileSkeleton({ label }: { label: string }) {
  return (
    <div className={TILE} aria-busy="true">
      <p className="text-footnote text-ink2">{label}</p>
      <span className="sr-only" role="status">
        Loading {label.toLowerCase()}
      </span>
      <Skeleton aria-hidden="true" className="h-9 w-[60%]" />
      <Skeleton aria-hidden="true" className="h-3.5 w-[75%]" />
    </div>
  );
}

/** A tile whose request failed: it says so in place with Retry, never a zero. */
export function StatTileError({ label, onRetry, retrying }: { label: string; onRetry: () => void; retrying: boolean }) {
  return (
    <div className={TILE} role="alert">
      <p className="text-footnote text-ink2">{label}</p>
      <p className="text-body-sm text-ink">Couldn't load this.</p>
      <button type="button" onClick={onRetry} disabled={retrying} className="w-fit rounded-sm text-subhead text-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40 disabled:opacity-50">
        Retry
      </button>
    </div>
  );
}
