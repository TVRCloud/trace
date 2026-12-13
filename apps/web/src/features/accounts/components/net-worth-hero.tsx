import { NET_WORTH_PART_LABELS, NET_WORTH_RANGES, type NetWorth, type NetWorthPart, type NetWorthRange } from "@trace/shared/net-worth";
import { formatMoney } from "@trace/shared/money";
import { TrendingDown, TrendingUp } from "lucide-react";
import { useState } from "react";
import { HeroSurface } from "@/components/brand/hero-surface";
import { describeError } from "@/lib/api-error";
import { cn } from "@/lib/utils";
import { useCountUp } from "../hooks/use-count-up";
import { useNetWorthTrend } from "../hooks/use-net-worth-trend";
import { Sparkline } from "./sparkline";

const PART_COLORS: Record<NetWorthPart, string> = {
  cash: "var(--t-row-blue)",
  savings: "var(--t-row-teal)",
  investments: "var(--t-row-indigo)",
  other: "var(--t-row-graphite)",
  owed: "var(--t-row-red)",
};

const RANGE_WORDS: Record<NetWorthRange, string> = { "1M": "a month ago", "3M": "3 months ago", "1Y": "a year ago", All: "the start" };

/**
 * The Accounts hero (old AccountsHero): net worth counting up, how it moved
 * over the chosen range, a trend line, the range switch and a split bar of
 * what makes it up. One bold thing on the page.
 */
export function NetWorthHero({ worth, className }: { worth: NetWorth; className?: string }) {
  const [range, setRange] = useState<NetWorthRange>("1M");
  const trend = useNetWorthTrend(worth.total, range);
  const shown = useCountUp(worth.total);
  const parts = (Object.keys(NET_WORTH_PART_LABELS) as NetWorthPart[]).filter((p) => worth.parts[p] > 0);
  const whole = parts.reduce((sum, p) => sum + worth.parts[p], 0) || 1;
  const up = trend.change > 0;

  return (
    <HeroSurface as="section" aria-label="Net worth" className={cn("p-6", className)}>
      <p className="text-caption text-hero-ink2">Net worth</p>
      {/* The count-up is for the eyes: screen readers hear the final figure once, and again only when it really changes. */}
      <p className="tabular mt-1 font-display text-figure" aria-hidden="true">
        {formatMoney(shown, { whole: true })}
      </p>
      <p className="sr-only" aria-live="polite">
        {formatMoney(worth.total, { whole: true })}
      </p>
      {trend.failed ? (
        <div role="alert" className="mt-1 flex flex-wrap items-center gap-x-2 gap-y-1 text-footnote text-hero-ink2">
          <span>{describeError(trend.error, "load how it moved")}</span>
          <button
            type="button"
            onClick={trend.retry}
            disabled={trend.retrying}
            className="rounded-sm font-semibold text-link underline-offset-4 outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40 disabled:opacity-50"
          >
            Retry
          </button>
        </div>
      ) : trend.loading ? (
        <p className="mt-1 text-footnote text-hero-ink2" aria-busy="true">
          <span className="sr-only">Loading how it moved</span>
          <span aria-hidden="true" className="inline-block h-3.5 w-[45%] rounded-md bg-card2 motion-safe:animate-[pulse_1.5s_ease-in-out_infinite]" />
        </p>
      ) : (
        <p className="mt-1 flex items-center gap-1.5 text-footnote text-hero-ink2">
          {trend.change === 0 ? (
            `No change since ${RANGE_WORDS[range]}`
          ) : (
            <>
              {up ? <TrendingUp className="size-4 text-income" aria-hidden="true" /> : <TrendingDown className="size-4 text-expense" aria-hidden="true" />}
              <span className="text-hero-ink">
                {formatMoney(Math.abs(trend.change), { whole: true })} {up ? "more" : "less"}
              </span>
              than {RANGE_WORDS[range]}
            </>
          )}
        </p>
      )}

      {/* No line while it loads or failed: an empty band of the same height, never a fake flat trend. */}
      {trend.values.length ? <Sparkline values={trend.values} className="mt-4 h-14 w-full text-hero-ink" /> : <div className="mt-4 h-14" aria-hidden="true" />}

      <div role="radiogroup" aria-label="Range" className="mt-3 flex gap-1 rounded-full bg-card2 p-1">
        {(Object.keys(NET_WORTH_RANGES) as NetWorthRange[]).map((r) => (
          <button
            key={r}
            type="button"
            role="radio"
            aria-checked={range === r}
            onClick={() => setRange(r)}
            className={cn(
              "h-9 flex-1 rounded-full text-footnote font-semibold outline-none transition-colors focus-visible:ring-3 focus-visible:ring-ring/40",
              range === r ? "bg-primary text-primary-foreground" : "text-hero-ink2 hover:text-hero-ink",
            )}
          >
            {r}
          </button>
        ))}
      </div>

      {parts.length ? (
        <>
          <div className="mt-5 flex h-2 gap-0.5 overflow-hidden rounded-full" aria-hidden="true">
            {parts.map((p) => (
              <span key={p} className="h-full" style={{ flexGrow: worth.parts[p] / whole, backgroundColor: PART_COLORS[p] }} />
            ))}
          </div>
          <ul className="mt-3 flex flex-wrap gap-x-4 gap-y-1.5 text-caption text-hero-ink2">
            {parts.map((p) => (
              <li key={p} className="flex items-center gap-1.5">
                <span className="size-2 rounded-full" style={{ backgroundColor: PART_COLORS[p] }} aria-hidden="true" />
                {NET_WORTH_PART_LABELS[p]} <span className="tabular text-hero-ink">{formatMoney(worth.parts[p], { whole: true })}</span>
              </li>
            ))}
          </ul>
        </>
      ) : null}
    </HeroSurface>
  );
}
