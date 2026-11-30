import { cn } from "@/lib/utils";
import { HeroSurface } from "./hero-surface";

// The hero card from the mobile app (HeroCard + OverviewHero): the one bold
// surface (see hero-surface.tsx) holding the one bold figure. Sample data, for show.

const days = [
  { d: "M", v: 0.42 },
  { d: "T", v: 0.68 },
  { d: "W", v: 0.3 },
  { d: "T", v: 0.88 },
  { d: "F", v: 0.55 },
  { d: "S", v: 1 },
  { d: "S", v: 0.24 },
];

export function HeroCard({ className }: { className?: string }) {
  return (
    <HeroSurface
      as="figure"
      className={cn("p-6 shadow-[0_24px_60px_-20px_rgb(0_0_0/0.55)]", className)}
      aria-label="Example: spent this week ₹8,420, with a Swiggy payment of ₹412 captured from an HDFC SMS"
    >
      <figcaption className="flex items-baseline justify-between text-caption text-hero-ink2">
        <span>Spent this week</span>
        <span>Nov 22 – 28</span>
      </figcaption>
      <p className="tabular mt-2 font-display text-figure">
        ₹8,420
      </p>
      <p className="mt-1 text-footnote text-hero-ink2">
        <span className="text-[var(--t-fixed-glow-gold)]">₹1,230 less</span> than by now last week
      </p>

      <div className="mt-6 flex h-28 gap-2" aria-hidden="true">
        {days.map((day, i) => (
          <div key={i} className="flex h-full flex-1 flex-col items-center gap-1.5">
            <div className="flex w-full flex-1 items-end">
              <div
                className={cn(
                  "w-full origin-bottom animate-[grow_700ms_var(--ease-settle)_both] rounded-[0.25rem]",
                  day.v === 1 ? "bg-hero-ink" : "bg-white/16",
                )}
                style={{ height: `${Math.round(day.v * 100)}%`, animationDelay: `${i * 45}ms` }}
              />
            </div>
            <span className={cn("text-caption2", day.v === 1 ? "text-hero-ink" : "text-hero-ink2/70")}>{day.d}</span>
          </div>
        ))}
      </div>

      <div className="mt-6 flex items-center gap-3 rounded-lg bg-white/6 p-3 ring-1 ring-white/8 backdrop-blur-sm">
        <span className="grid size-10 place-items-center rounded-full bg-[var(--t-row-amber)] text-subhead font-semibold text-white" aria-hidden="true">
          S
        </span>
        <div className="min-w-0 flex-1">
          <p className="truncate text-subhead">Swiggy</p>
          <p className="truncate text-footnote text-hero-ink2">From an HDFC SMS · just now</p>
        </div>
        <p className="tabular text-subhead">−₹412</p>
      </div>
    </HeroSurface>
  );
}
