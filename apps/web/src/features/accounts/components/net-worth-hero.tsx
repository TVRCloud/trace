import { NET_WORTH_PART_LABELS, NET_WORTH_RANGES, type NetWorth, type NetWorthPart, type NetWorthRange } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { TrendingDown, TrendingUp } from "lucide-react";
import { useState } from "react";
import { cn } from "@/lib/utils";
import { useCountUp } from "../hooks/use-count-up";
import { useNetWorthTrend } from "../hooks/use-net-worth-trend";
import { Sparkline } from "./sparkline";

const PART_COLORS: Record<NetWorthPart, string> = {
  cash: "var(--t-row-blue)",
  savings: "var(--t-row-teal)",
  investments: "var(--t-row-yellow)",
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
    <section
      aria-label="Net worth"
      className={cn("relative isolate overflow-hidden rounded-xl p-6 text-hero-ink shadow-[0_24px_60px_-20px_rgb(0_0_0/0.55)] ring-1 ring-white/8", className)}
      style={{ background: "linear-gradient(160deg, var(--t-hero-from), var(--t-hero-to))" }}
    >
      <div
        aria-hidden="true"
        className="pointer-events-none absolute inset-0 -z-10"
        style={{
          backgroundImage:
            "radial-gradient(70% 60% at 100% 105%, color-mix(in srgb, var(--t-fixed-glow-ember) 42%, transparent), transparent 70%), radial-gradient(60% 50% at -5% -10%, color-mix(in srgb, var(--t-fixed-glow-slate) 40%, transparent), transparent 70%)",
        }}
      />
      <p className="text-caption text-hero-ink2">Net worth</p>
      <p className="tabular mt-1 font-display text-figure" aria-live="polite">
        {formatMoney(shown, { whole: true })}
      </p>
      <p className="mt-1 flex items-center gap-1.5 text-footnote text-hero-ink2">
        {trend.change === 0 ? (
          `No change since ${RANGE_WORDS[range]}`
        ) : (
          <>
            {up ? <TrendingUp className="size-4" aria-hidden="true" /> : <TrendingDown className="size-4" aria-hidden="true" />}
            <span className="text-[var(--t-fixed-glow-gold)]">
              {formatMoney(Math.abs(trend.change), { whole: true })} {up ? "more" : "less"}
            </span>
            than {RANGE_WORDS[range]}
          </>
        )}
      </p>

      <Sparkline values={trend.values} className="mt-4 h-14 w-full text-hero-ink" />

      <div role="radiogroup" aria-label="Range" className="mt-3 flex gap-1 rounded-full bg-white/8 p-1">
        {(Object.keys(NET_WORTH_RANGES) as NetWorthRange[]).map((r) => (
          <button
            key={r}
            type="button"
            role="radio"
            aria-checked={range === r}
            onClick={() => setRange(r)}
            className={cn(
              "h-9 flex-1 rounded-full text-footnote font-semibold outline-none transition-colors focus-visible:ring-3 focus-visible:ring-ring/40",
              range === r ? "bg-hero-ink text-[var(--t-hero-to)]" : "text-hero-ink2 hover:text-hero-ink",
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
    </section>
  );
}
