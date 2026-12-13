import type { MonthPace } from "../utils/month-pace";

/** The month as a track: the fill is what is spent, the ember tick is where today should end. Drawn only; the hero's text carries the meaning. */
export function MonthTrack({ pace }: { pace: Pick<MonthPace, "spentPct" | "todayPct"> }) {
  return (
    <div aria-hidden="true" className="relative mt-6 h-2 rounded-full bg-hero-line">
      <div className="absolute inset-y-0 left-0 rounded-full bg-hero-home-bar" style={{ width: `${pace.spentPct}%` }} />
      <div className="absolute -top-1.5 h-5 w-1 -translate-x-1/2 rounded-full bg-hero-home-today ring-2 ring-hero-home-end" style={{ left: `${pace.todayPct}%` }} />
    </div>
  );
}
