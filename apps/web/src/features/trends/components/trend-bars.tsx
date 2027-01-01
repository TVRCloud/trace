import { useState } from "react";
import { formatWhole } from "@trace/shared/money";
import { BUCKET_COLORS } from "@trace/shared/plan-buckets";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import type { TrendsPeriod } from "@/lib/trends";
import { CHART_HEIGHT, SLOT, type SegmentKind, layoutBars } from "../utils/trends-chart";
import { barLabel, chartSummary, shortMonth, spentTotal } from "../utils/trends-text";

const KIND_COLOR: Record<SegmentKind, string> = {
  needs: BUCKET_COLORS.need,
  wants: BUCKET_COLORS.want,
  unsorted: BUCKET_COLORS.unsorted,
  saved: BUCKET_COLORS.savings,
  spent: BUCKET_COLORS.unsorted,
};

/** What each colour stands for; words beside the swatch, so colour is never the only cue. */
function Legend({ plain }: { plain: boolean }) {
  const items: [string, string][] = plain
    ? [["Spent", KIND_COLOR.spent], ["Saved", KIND_COLOR.saved]]
    : [["Needs", KIND_COLOR.needs], ["Wants", KIND_COLOR.wants], ["Not sorted", KIND_COLOR.unsorted], ["Saved", KIND_COLOR.saved]];
  return (
    <ul className="flex flex-wrap items-center gap-x-4 gap-y-1 text-footnote text-ink2">
      {items.map(([label, color]) => (
        <li key={label} className="flex items-center gap-1.5">
          <span className="size-2.5 rounded-full" style={{ backgroundColor: color }} aria-hidden="true" />
          {label}
        </li>
      ))}
      <li className="flex items-center gap-1.5">
        <span className="h-0.5 w-3 bg-ink" aria-hidden="true" />
        Received
      </li>
    </ul>
  );
}

/**
 * One stacked bar per period (needs, wants, not sorted, saved from the bottom) with a tick at what was received. Hand-drawn SVG
 * in a fluid viewBox: no chart library. Each bar is a button over its column: Tab or the arrow keys move between them, the
 * line under the chart shows the focused bar's figures, Enter or a tap selects the period. A table below is the text version.
 */
export function TrendBars({ periods, firstDate, plain, selected, onSelect }: { periods: TrendsPeriod[]; firstDate: string | null; plain: boolean; selected: string; onSelect: (key: string) => void }) {
  const { mask } = useHideBalance();
  const [active, setActive] = useState<string | null>(null);
  const bars = layoutBars(periods, plain);
  const shown = periods.find((p) => p.key === (active ?? selected)) ?? periods.at(-1);
  const move = (e: React.KeyboardEvent<HTMLButtonElement>, step: number) => {
    const buttons = [...(e.currentTarget.parentElement?.querySelectorAll("button") ?? [])];
    const next = buttons[buttons.indexOf(e.currentTarget) + step];
    if (next) {
      e.preventDefault();
      next.focus();
    }
  };

  return (
    <div role="group" aria-label="Spending by month" aria-describedby="trends-chart-summary" className="flex flex-1 flex-col gap-3">
      <p id="trends-chart-summary" className="sr-only">
        {chartSummary(periods, firstDate)}
      </p>
      <div className="relative min-h-[clamp(13rem,26vw,22rem)] flex-1">
        <svg viewBox={`0 0 ${periods.length * SLOT} ${CHART_HEIGHT}`} preserveAspectRatio="none" className="absolute inset-0 size-full overflow-visible" aria-hidden="true">
          <line x1={0} x2={periods.length * SLOT} y1={CHART_HEIGHT} y2={CHART_HEIGHT} className="stroke-line2" strokeWidth={1} vectorEffect="non-scaling-stroke" />
          {bars.map((bar, i) => {
            const p = periods[i];
            const on = bar.key === selected;
            return (
              <g key={bar.key} opacity={on ? 1 : 0.5}>
                {bar.segments.map((s) => (
                  <rect key={s.kind} x={bar.x} y={s.y} width={bar.width} height={s.height} style={{ fill: KIND_COLOR[s.kind] }} />
                ))}
                {p?.current && bar.height > 0 ? <rect x={bar.x} y={bar.top} width={bar.width} height={bar.height} className="fill-none stroke-ink2" strokeDasharray="4 3" strokeWidth={1} vectorEffect="non-scaling-stroke" /> : null}
                {bar.incomeY !== null ? <line x1={bar.x - 6} x2={bar.x + bar.width + 6} y1={bar.incomeY} y2={bar.incomeY} className="stroke-ink" strokeWidth={2} vectorEffect="non-scaling-stroke" /> : null}
              </g>
            );
          })}
        </svg>
        <div className="absolute inset-0 grid" style={{ gridTemplateColumns: `repeat(${periods.length}, minmax(0, 1fr))` }}>
          {periods.map((p) => (
            <button
              key={p.key}
              type="button"
              aria-label={barLabel(p, plain)}
              aria-pressed={p.key === selected}
              onClick={() => onSelect(p.key)}
              onFocus={() => setActive(p.key)}
              onBlur={() => setActive(null)}
              onMouseEnter={() => setActive(p.key)}
              onMouseLeave={() => setActive(null)}
              onKeyDown={(e) => (e.key === "ArrowRight" ? move(e, 1) : e.key === "ArrowLeft" ? move(e, -1) : undefined)}
              className={cn("rounded-md outline-none transition-colors hover:bg-card2/60 focus-visible:ring-3 focus-visible:ring-ring/40", p.key === selected && "bg-card2/40")}
            />
          ))}
        </div>
      </div>
      <div className="grid text-center text-footnote text-ink2" style={{ gridTemplateColumns: `repeat(${periods.length}, minmax(0, 1fr))` }} aria-hidden="true">
        {periods.map((p) => (
          <span key={p.key} className={cn("flex flex-col", p.key === selected && "text-ink")}>
            {shortMonth(p.key)}
            {p.current ? <span className="text-caption2 leading-tight">so far</span> : null}
          </span>
        ))}
      </div>
      {shown ? (
        <p className="tabular text-footnote text-ink2" aria-hidden="true">
          {mask(barLabel(shown, plain))}
        </p>
      ) : null}
      <Legend plain={plain} />
      <table className="sr-only">
        <caption>Spending by month</caption>
        <thead>
          <tr>
            <th scope="col">Month</th>
            {plain ? <th scope="col">Spent</th> : ["Needs", "Wants", "Not sorted"].map((h) => <th key={h} scope="col">{h}</th>)}
            <th scope="col">Saved</th>
            <th scope="col">Received</th>
          </tr>
        </thead>
        <tbody>
          {periods.map((p) => (
            <tr key={p.key}>
              <th scope="row">
                {shortMonth(p.key)} {p.key.slice(0, 4)}
                {p.current ? " (so far)" : ""}
              </th>
              {plain ? <td>{formatWhole(spentTotal(p))}</td> : [p.spent.needs, p.spent.wants, p.spent.unsorted].map((v, i) => <td key={i}>{formatWhole(v)}</td>)}
              <td>{formatWhole(p.saved)}</td>
              <td>{formatWhole(p.income)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
