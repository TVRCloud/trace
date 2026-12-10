import { type Overview, comparisonText } from "@trace/shared/overview";
import { formatMoney } from "@trace/shared/money";
import { TrendingDown, TrendingUp } from "lucide-react";
import { useState } from "react";
import { HeroSurface } from "@/components/brand/hero-surface";
import { cn } from "@/lib/utils";
import { usePeriodChoice } from "../hooks/use-period-choice";

const DAY_LETTERS = ["S", "M", "T", "W", "T", "F", "S"];
const SHORT_DAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
const SHORT_MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

function dayName(date: string): string {
  const d = new Date(`${date}T00:00:00Z`);
  return `${SHORT_DAYS[d.getUTCDay()]} ${d.getUTCDate()} ${SHORT_MONTHS[d.getUTCMonth()]}`;
}

/**
 * The Overview hero (old OverviewHero): spent this week or month with a
 * Week/Month switch, the comparison with last week or month by now, day bars
 * (hover or tap one for its amount; the ember accent marks today and the
 * picked day, the rest are a neutral step), then Came in, A usual day
 * and Balance.
 */
/** `balance` is null when the accounts didn't load: it shows as not loaded, never as ₹0. */
export function OverviewHero({ overview, balance }: { overview: Overview; balance: number | null }) {
  const [period, setPeriod] = usePeriodChoice();
  const [picked, setPicked] = useState<string | null>(null);
  const p = period === "week" ? overview.week : overview.month;
  const max = Math.max(1, ...p.days.map((d) => d.spent));
  const caption = comparisonText(p, period, (x) => formatMoney(x, { whole: true }));
  const pickedDay = p.days.find((d) => d.date === picked);
  const less = p.spent < p.previousSpent;

  return (
    <HeroSurface as="section" aria-label="Spending" className="p-6">
      <div className="flex items-center justify-between gap-3">
        <p className="text-caption text-hero-ink2">{period === "week" ? "Spent this week" : "Spent this month"}</p>
        <div role="radiogroup" aria-label="Period" className="flex rounded-full bg-card2 p-0.5">
          {(["week", "month"] as const).map((x) => (
            <button
              key={x}
              type="button"
              role="radio"
              aria-checked={period === x}
              onClick={() => setPeriod(x)}
              className={cn("h-8 rounded-full px-3 text-caption font-semibold outline-none focus-visible:ring-3 focus-visible:ring-ring/40", period === x ? "bg-primary text-primary-foreground" : "text-hero-ink2 hover:text-hero-ink")}
            >
              {x === "week" ? "Week" : "Month"}
            </button>
          ))}
        </div>
      </div>
      <p className="tabular mt-2 font-display text-figure">{formatMoney(p.spent, { whole: true })}</p>
      <p className="mt-1 flex items-center gap-1.5 text-footnote text-hero-ink2" aria-live="polite">
        {pickedDay ? (
          `${dayName(pickedDay.date)}: ${formatMoney(pickedDay.spent, { whole: true })} spent`
        ) : (
          <>
            {p.spent !== p.previousSpent && (p.spent || p.previousSpent) ? (
              less ? <TrendingDown className="size-4 text-income" aria-hidden="true" /> : <TrendingUp className="size-4 text-expense" aria-hidden="true" />
            ) : null}
            <span>{caption}</span>
          </>
        )}
      </p>

      <div className="mt-5 flex h-24 gap-1" onMouseLeave={() => setPicked(null)}>
        {p.days.map((d, i) => {
          const isToday = d.date === overview.today;
          const label = period === "week" ? DAY_LETTERS[new Date(`${d.date}T00:00:00Z`).getUTCDay()] : [1, 8, 15, 22, 29].includes(Number(d.date.slice(8))) ? String(Number(d.date.slice(8))) : "";
          return (
            <button
              key={d.date}
              type="button"
              aria-label={`${dayName(d.date)}: ${formatMoney(d.spent, { whole: true })} spent`}
              onMouseEnter={() => setPicked(d.date)}
              onFocus={() => setPicked(d.date)}
              onBlur={() => setPicked(null)}
              onClick={() => setPicked(picked === d.date ? null : d.date)}
              className="flex h-full min-w-0 flex-1 flex-col items-center gap-1 outline-none focus-visible:ring-2 focus-visible:ring-ring/40"
            >
              <span className="flex w-full flex-1 items-end">
                <span
                  className={cn(
                    "w-full origin-bottom animate-[grow_700ms_var(--ease-settle)_both] rounded-[0.2rem]",
                    // One lit bar: the picked day while one is picked, otherwise today.
                    (picked ? picked === d.date : isToday) ? "bg-hero" : picked ? "bg-hero-bar/45" : "bg-hero-bar",
                  )}
                  style={{ height: d.future ? "0.25rem" : `${Math.max(4, (d.spent / max) * 100)}%`, animationDelay: `${Math.min(i, 30) * 20}ms` }}
                />
              </span>
              <span className={cn("h-3 text-caption2", isToday ? "font-semibold text-hero-ink" : "text-hero-ink2")}>{label}</span>
            </button>
          );
        })}
      </div>

      <dl className="mt-5 grid grid-cols-3 gap-3 border-t border-hero-line pt-4">
        {[
          ["Came in", p.income],
          ["A usual day", overview.month.usualDay],
          ["Balance", balance],
        ].map(([label, value]) => (
          <div key={label as string} className="min-w-0">
            <dt className="text-caption text-hero-ink2">{label}</dt>
            <dd className="tabular truncate text-headline">
              {value === null ? (
                <>
                  <span aria-hidden="true">—</span>
                  <span className="sr-only">Not loaded</span>
                </>
              ) : (
                formatMoney(value as number, { whole: true })
              )}
            </dd>
          </div>
        ))}
      </dl>
    </HeroSurface>
  );
}
