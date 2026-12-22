import { useId } from "react";
import { spendChart } from "../utils/spend-chart";

const W = 600;
const H = 150;

/**
 * The month's spending as an ember area line ending in a glowing dot with its tooltip, the plan as a dashed straight
 * line, and the day labels under it. Drawn by hand in SVG; the whole thing is one image for screen readers, named by `label`.
 * `tooltip` is already masked. Nothing is drawn when there is no day to show.
 */
export function SpendChart({ spent, days, planTotal, tooltip, label }: { spent: readonly number[]; days: number; planTotal: number | null; tooltip: string; label: string }) {
  const id = useId();
  const chart = spendChart(spent, days, planTotal, W, H);
  if (!chart) return <div aria-hidden="true" className="h-36" />;
  const xPct = (chart.last.x / W) * 100;
  const yPct = (chart.last.y / H) * 100;
  // Near the right edge the tooltip hangs to the left of the dot, near the left edge to the right, so it never clips.
  const align = xPct > 60 ? "-translate-x-[calc(100%-0.75rem)]" : xPct < 25 ? "-translate-x-3" : "-translate-x-1/2";
  return (
    <figure role="img" aria-label={label} className="relative mt-4 pt-9">
      <div className="relative h-28">
        <svg aria-hidden="true" viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="none" className="size-full overflow-visible">
          <defs>
            <linearGradient id={id} x1="0" y1="0" x2="0" y2="1">
              <stop offset="0" stopColor="var(--t-ember-start)" stopOpacity="0.4" />
              <stop offset="1" stopColor="var(--t-ember-start)" stopOpacity="0" />
            </linearGradient>
          </defs>
          {chart.plan ? <line x1={chart.plan.x1} y1={chart.plan.y1} x2={chart.plan.x2} y2={chart.plan.y2} stroke="var(--t-ink3)" strokeWidth="1.5" strokeDasharray="5 5" vectorEffect="non-scaling-stroke" /> : null}
          {chart.area ? <path d={chart.area} fill={`url(#${id})`} /> : null}
          {chart.line ? <path d={chart.line} fill="none" stroke="var(--t-ember-start)" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round" vectorEffect="non-scaling-stroke" /> : null}
        </svg>
        <span aria-hidden="true" className="absolute size-5 -translate-x-1/2 -translate-y-1/2 rounded-full bg-hero opacity-30" style={{ left: `${xPct}%`, top: `${yPct}%` }} />
        <span aria-hidden="true" className="absolute size-2.5 -translate-x-1/2 -translate-y-1/2 rounded-full bg-[var(--t-ember-start)] ring-2 ring-hero-surface" style={{ left: `${xPct}%`, top: `${yPct}%` }} />
        <span aria-hidden="true" className={`tabular pointer-events-none absolute w-max max-w-[90%] -translate-y-[calc(100%+0.75rem)] rounded-chip bg-card2 px-2.5 py-1 text-caption2 font-semibold text-ink shadow-md ring-1 ring-line2 ${align}`} style={{ left: `${xPct}%`, top: `${yPct}%` }}>
          {tooltip}
        </span>
      </div>
      <div aria-hidden="true" className="relative mt-2 h-4 text-caption2 text-ink3">
        {chart.ticks.map((t, i) => (
          <span key={t.day} className={`tabular absolute top-0 ${i === 0 ? "" : i === chart.ticks.length - 1 ? "-translate-x-full" : "-translate-x-1/2"}`} style={{ left: `${(t.x / W) * 100}%` }}>
            {t.day}
          </span>
        ))}
      </div>
    </figure>
  );
}
