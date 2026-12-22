import { NET_WORTH_PART_LABELS, NET_WORTH_RANGES, type NetWorth, type NetWorthPart, type NetWorthRange } from "@trace/shared/net-worth";
import { formatMoney, formatShown } from "@trace/shared/money";
import { TrendingDown, TrendingUp } from "lucide-react";
import { useState } from "react";
import { Card } from "@/components/layout/card";
import { Segmented } from "@/components/ui/segmented";
import { Skeleton } from "@/components/ui/skeleton";
import { TextLink } from "@/components/ui/text-link";
import { useHideBalance } from "@/hooks/use-hide-balance";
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

const RANGE_OPTIONS = (Object.keys(NET_WORTH_RANGES) as NetWorthRange[]).map((r) => ({ value: r, label: r }));
const RANGE_WORDS: Record<NetWorthRange, string> = { "1M": "a month ago", "3M": "3 months ago", "1Y": "a year ago", All: "the start" };

/**
 * The Accounts hero (old AccountsHero): net worth counting up, how it moved
 * over the chosen range, a trend line, the range switch and a split bar of
 * what makes it up. One bold thing on the page.
 */
export function NetWorthHero({ worth, className }: { worth: NetWorth; className?: string }) {
  const { mask } = useHideBalance();
  const [range, setRange] = useState<NetWorthRange>("1M");
  const trend = useNetWorthTrend(worth.total, range);
  const shown = useCountUp(worth.total);
  const parts = (Object.keys(NET_WORTH_PART_LABELS) as NetWorthPart[]).filter((p) => worth.parts[p] > 0);
  const whole = parts.reduce((sum, p) => sum + worth.parts[p], 0) || 1;
  const up = trend.change > 0;

  return (
    <Card aria-label="Net worth" className={cn("gap-0", className)}>
      <div className="flex items-center justify-between gap-3">
        <p className="text-footnote text-ink2">Net worth</p>
        <Segmented size="sm" label="Range" value={range} options={RANGE_OPTIONS} onChange={setRange} className="shrink-0" />
      </div>
      {/* The count-up is for the eyes: screen readers hear the final figure once, and again only when it really changes. */}
      <p className="tabular font-display text-figure" aria-hidden="true">
        {mask(shown === worth.total ? formatShown(shown) : formatMoney(Math.round(shown / 100) * 100, { whole: true }))}
      </p>
      <p className="sr-only" aria-live="polite">
        {mask(formatShown(worth.total))}
      </p>
      {trend.failed ? (
        <div role="alert" className="mt-1 flex flex-wrap items-center gap-x-2 gap-y-1 text-footnote text-ink2">
          <span>{describeError(trend.error, "load how it moved")}</span>
          <TextLink onClick={trend.retry} disabled={trend.retrying} size="footnote">
            Retry
          </TextLink>
        </div>
      ) : trend.loading ? (
        <p className="mt-1 text-footnote text-ink2" aria-busy="true">
          <span className="sr-only">Loading how it moved</span>
          <Skeleton aria-hidden="true" className="inline-block h-3.5 w-[45%] align-middle" />
        </p>
      ) : (
        <p className="mt-1 flex items-center gap-1.5 text-footnote text-ink2">
          {trend.change === 0 ? (
            `No change since ${RANGE_WORDS[range]}`
          ) : (
            <>
              {up ? <TrendingUp className="size-4 text-income" aria-hidden="true" /> : <TrendingDown className="size-4 text-expense" aria-hidden="true" />}
              <span className="text-ink">
                {mask(formatMoney(Math.abs(trend.change), { whole: true }))} {up ? "more" : "less"}
              </span>
              than {RANGE_WORDS[range]}
            </>
          )}
        </p>
      )}

      {/* No line while it loads or failed: an empty band of the same height, never a fake flat trend. */}
      {trend.values.length ? <Sparkline values={trend.values} className="mt-4 h-[clamp(5rem,12vw,9rem)] w-full flex-1 text-ink" /> : <div className="mt-4 h-[clamp(5rem,12vw,9rem)] flex-1" aria-hidden="true" />}

      {parts.length ? (
        <>
          <div className="mt-5 flex h-2 gap-0.5 overflow-hidden rounded-full" aria-hidden="true">
            {parts.map((p) => (
              <span key={p} className="h-full" style={{ flexGrow: worth.parts[p] / whole, backgroundColor: PART_COLORS[p] }} />
            ))}
          </div>
          <ul className="mt-3 flex flex-wrap gap-x-4 gap-y-1.5 text-footnote text-ink2">
            {parts.map((p) => (
              <li key={p} className="flex items-center gap-1.5">
                <span className="size-2 rounded-full" style={{ backgroundColor: PART_COLORS[p] }} aria-hidden="true" />
                {NET_WORTH_PART_LABELS[p]} <span className="tabular text-ink">{mask(formatMoney(worth.parts[p], { whole: true }))}</span>
              </li>
            ))}
          </ul>
        </>
      ) : null}
    </Card>
  );
}
