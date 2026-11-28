import { type Overview, comparisonText } from "@trace/shared/overview";
import { formatMoney } from "@trace/shared/money";
import { TrendingDown, TrendingUp } from "lucide-react";
import { useState } from "react";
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
 * (hover or tap one for its amount, today lit), then Came in, A usual day
 * and Balance.
 */
export function OverviewHero({ overview, balance }: { overview: Overview; balance: number }) {
  const [period, setPeriod] = usePeriodChoice();
  const [picked, setPicked] = useState<string | null>(null);
  const p = period === "week" ? overview.week : overview.month;
  const max = Math.max(1, ...p.days.map((d) => d.spent));
  const caption = comparisonText(p, period, (x) => formatMoney(x, { whole: true }));
  const pickedDay = p.days.find((d) => d.date === picked);
  const less = p.spent < p.previousSpent;

  return (
    <section
      aria-label="Spending"
      className="relative isolate overflow-hidden rounded-xl p-6 text-hero-ink shadow-[0_24px_60px_-20px_rgb(0_0_0/0.55)] ring-1 ring-white/8"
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
      <div className="flex items-center justify-between gap-3">
        <p className="text-caption text-hero-ink2">{period === "week" ? "Spent this week" : "Spent this month"}</p>
        <div role="radiogroup" aria-label="Period" className="flex rounded-full bg-white/8 p-0.5">
          {(["week", "month"] as const).map((x) => (
            <button
              key={x}
              type="button"
              role="radio"
              aria-checked={period === x}
              onClick={() => setPeriod(x)}
              className={cn("h-8 rounded-full px-3 text-caption font-semibold outline-none focus-visible:ring-3 focus-visible:ring-ring/40", period === x ? "bg-hero-ink text-[var(--t-hero-to)]" : "text-hero-ink2")}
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
              less ? <TrendingDown className="size-4" aria-hidden="true" /> : <TrendingUp className="size-4" aria-hidden="true" />
            ) : null}
            <span className={less ? "text-[var(--t-fixed-glow-gold)]" : undefined}>{caption}</span>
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
                    isToday ? "bg-hero-ink shadow-[0_0_1rem_color-mix(in_srgb,var(--t-fixed-glow-ember)_70%,transparent)]" : picked === d.date ? "bg-white/40" : "bg-white/16",
                  )}
                  style={{ height: d.future ? "0.25rem" : `${Math.max(4, (d.spent / max) * 100)}%`, animationDelay: `${Math.min(i, 30) * 20}ms` }}
                />
              </span>
              <span className={cn("h-3 text-caption2", isToday ? "text-hero-ink" : "text-hero-ink2/70")}>{label}</span>
            </button>
          );
        })}
      </div>

      <dl className="mt-5 grid grid-cols-3 gap-3 border-t border-white/10 pt-4">
        {[
          ["Came in", p.income],
          ["A usual day", overview.month.usualDay],
          ["Balance", balance],
        ].map(([label, value]) => (
          <div key={label as string} className="min-w-0">
            <dt className="text-caption text-hero-ink2">{label}</dt>
            <dd className="tabular truncate text-headline">{formatMoney(value as number, { whole: true })}</dd>
          </div>
        ))}
      </dl>
    </section>
  );
}
