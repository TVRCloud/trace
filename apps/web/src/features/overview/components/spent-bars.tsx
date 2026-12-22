import { shortMonth } from "@trace/shared/dates";
import { formatCompact, formatWhole } from "@trace/shared/money";
import { cn } from "@/lib/utils";
import { type Bar, monthYear, tooltipAnchor } from "../utils/bars";

const ANCHOR = { start: "left-0", center: "left-1/2 -translate-x-1/2", end: "right-0" } as const;

/**
 * The stacked monthly bars (hand-drawn, no chart library): spent at the bottom, kept above it, the chosen month lit in ember
 * with its tooltip, the axis on the left. Every month is a real button (its label says what was spent and kept), so the
 * chart works by keyboard and screen reader; the picture itself is hidden from them. `hidden` (Hide balance) swaps the
 * amounts for dots and keeps only the shape.
 */
export function SpentBars({ bars, ticks, active, onActive, hidden }: { bars: Bar[]; ticks: number[]; active: string; onActive: (key: string) => void; hidden: boolean }) {
  const dots = "••••";
  // Twelve months don't fit at full width beside the axis: tighter gaps and one-letter month names.
  const dense = bars.length > 6;
  return (
    <div className="mt-4 flex min-h-[11.25rem] flex-1 gap-2">
      <div aria-hidden="true" className="flex flex-col justify-between pb-5 text-caption2 text-ink3">
        {ticks.map((t) => (
          <span key={t} className="tabular">
            {hidden ? "•" : formatCompact(t)}
          </span>
        ))}
      </div>
      <div role="group" aria-label="Spent and kept by month" className={cn("flex min-w-0 flex-1 items-stretch", dense ? "gap-1" : "gap-2.5")}>
        {bars.map((b, index) => {
          const lit = b.key === active;
          return (
            <button
              key={b.key}
              type="button"
              aria-pressed={lit}
              aria-label={hidden ? monthYear(b.key) : `${monthYear(b.key)}: spent ${formatWhole(b.spent)}, kept ${formatWhole(b.kept)}`}
              onClick={() => onActive(b.key)}
              onMouseEnter={() => onActive(b.key)}
              onFocus={() => onActive(b.key)}
              className="group flex min-w-0 flex-1 flex-col items-center justify-end gap-1.5 rounded-sm outline-none focus-visible:ring-3 focus-visible:ring-ring/40"
            >
              <span aria-hidden="true" className="flex w-full max-w-[1.875rem] flex-1 flex-col justify-end">
                <span className="relative flex flex-col-reverse gap-[0.1875rem]" style={{ height: `${b.heightPercent}%` }}>
                  {lit ? (
                    <span className={cn("absolute -top-11 z-10 rounded-sm bg-card2 px-2.5 py-1 text-center text-caption2 leading-tight whitespace-nowrap text-ink ring-1 ring-line", ANCHOR[tooltipAnchor(index, bars.length)])}>
                      <span className="block text-ink2">{monthYear(b.key)}</span>
                      <span className="block font-extrabold">{hidden ? dots : `+${formatCompact(b.kept, { sign: true })} kept`}</span>
                    </span>
                  ) : null}
                  <span
                    className={cn("rounded-b-chip rounded-t-[0.25rem]", lit ? "bg-gradient-to-b from-ember-start to-hero shadow-[0_0_1.25rem_color-mix(in_oklab,var(--t-hero)_40%,transparent)]" : "bg-chart-spent")}
                    style={{ flexGrow: b.spentShare, flexBasis: 0 }}
                  />
                  {b.kept > 0 ? <span className={cn("rounded-t-chip rounded-b-[0.25rem]", lit ? "bg-ink" : "bg-chart-kept")} style={{ flexGrow: 100 - b.spentShare, flexBasis: 0 }} /> : null}
                </span>
              </span>
              <span aria-hidden="true" className={cn("text-caption2", lit ? "font-extrabold text-ink" : "text-ink3")}>
                {dense ? shortMonth(b.key).slice(0, 1) : shortMonth(b.key)}
              </span>
            </button>
          );
        })}
      </div>
    </div>
  );
}
