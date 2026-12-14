import type { Overview } from "@trace/shared/overview";
import { cn } from "@/lib/utils";

const DAY_LETTERS = ["S", "M", "T", "W", "T", "F", "S"];

/** The week's seven day bars: today in the ember accent, later days a short stub. Drawn only; the hero's text carries the meaning. */
export function WeekBars({ days, today, className }: { days: Overview["week"]["days"]; today: string; className?: string }) {
  const max = Math.max(1, ...days.map((d) => d.spent));
  return (
    <div aria-hidden="true" className={cn("flex h-20 gap-1.5", className)}>
      {days.map((d, i) => {
        const isToday = d.date === today;
        return (
          <div key={d.date} className="flex h-full min-w-0 flex-1 flex-col items-center gap-1.5">
            <span className="relative w-full flex-1">
              <span
                className={cn("absolute inset-x-0 bottom-0 origin-bottom animate-[grow_700ms_var(--ease-settle)_both] rounded-sm", isToday ? "bg-hero-home-today" : d.future ? "bg-hero-line" : "bg-hero-home-bar")}
                style={{ height: d.future ? "0.25rem" : `${Math.max(4, (d.spent / max) * 100)}%`, animationDelay: `${i * 20}ms` }}
              />
            </span>
            <span className={cn("text-caption2", isToday ? "font-semibold text-hero-ink" : "text-hero-ink2")}>{DAY_LETTERS[new Date(`${d.date}T00:00:00Z`).getUTCDay()]}</span>
          </div>
        );
      })}
    </div>
  );
}
