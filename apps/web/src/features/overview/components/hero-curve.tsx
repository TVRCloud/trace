import type { Overview } from "@trace/shared/overview";
import { spendCurve } from "../utils/spend-curve";
import { WeekBars } from "./week-bars";

const W = 600;
const H = 260;

/**
 * The hero's decoration, bottom right: the month's spending so far as an ember area curve; with fewer than three days
 * of the month it falls back to the week's day bars. Drawn only (hidden from screen readers): the hero's words carry the meaning.
 */
export function HeroCurve({ overview }: { overview: Overview }) {
  const curve = spendCurve(overview.month.days, W, H);
  if (!curve) {
    return (
      <div aria-hidden="true" className="pointer-events-none absolute right-[clamp(1.25rem,2.5vw,1.875rem)] bottom-[clamp(1rem,2vw,1.5rem)] hidden w-[min(40%,16rem)] opacity-80 md:block">
        <WeekBars days={overview.week.days} today={overview.today} />
      </div>
    );
  }
  return (
    <div aria-hidden="true" className="pointer-events-none absolute right-0 bottom-0 h-[70%] w-[62%] opacity-90">
      <svg viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="none" className="size-full overflow-visible">
        <defs>
          <linearGradient id="home-curve" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0" style={{ stopColor: "var(--t-hero-home-today)", stopOpacity: 0.45 }} />
            <stop offset="1" style={{ stopColor: "var(--t-hero-home-today)", stopOpacity: 0 }} />
          </linearGradient>
        </defs>
        <path d={curve.area} fill="url(#home-curve)" />
        <path d={curve.line} fill="none" strokeWidth="2.5" vectorEffect="non-scaling-stroke" style={{ stroke: "var(--t-hero-home-today)" }} />
      </svg>
      <span
        className="absolute size-2.5 -translate-x-1/2 -translate-y-1/2 rounded-full bg-hero-home-today ring-[3px] ring-hero-home-end"
        style={{ left: `${(curve.last.x / W) * 100}%`, top: `${(curve.last.y / H) * 100}%` }}
      />
    </div>
  );
}
