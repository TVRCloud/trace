import { cn } from "@/lib/utils";

// The hero card from the mobile app (HeroCard + OverviewHero): graphite in
// both themes, fine grain, warm ember light low in one corner and cool slate
// light high in the other; holds the one bold figure. Sample data, for show.

const days = [
  { d: "M", v: 0.42 },
  { d: "T", v: 0.68 },
  { d: "W", v: 0.3 },
  { d: "T", v: 0.88 },
  { d: "F", v: 0.55 },
  { d: "S", v: 1 },
  { d: "S", v: 0.24 },
];

// Fine grain: specks of light so the graphite reads matte, not flat paint.
const grain =
  "url(\"data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='120' height='120'%3E%3Cfilter id='n'%3E%3CfeTurbulence type='fractalNoise' baseFrequency='.9' numOctaves='2' stitchTiles='stitch'/%3E%3CfeColorMatrix values='0 0 0 0 1 0 0 0 0 1 0 0 0 0 1 0 0 0 .09 0'/%3E%3C/filter%3E%3Crect width='120' height='120' filter='url(%23n)'/%3E%3C/svg%3E\")";

export function HeroCard({ className }: { className?: string }) {
  return (
    <figure
      className={cn(
        "relative isolate overflow-hidden rounded-xl p-6 text-hero-ink shadow-[0_24px_60px_-20px_rgb(0_0_0/0.55)] ring-1 ring-white/8",
        className,
      )}
      style={{ background: "linear-gradient(160deg, var(--t-hero-from), var(--t-hero-to))" }}
      aria-label="Example: spent this week ₹8,420, with a Swiggy payment of ₹412 captured from an HDFC SMS"
    >
      <div
        aria-hidden="true"
        className="pointer-events-none absolute inset-0 -z-10"
        style={{
          backgroundImage: `radial-gradient(70% 60% at 100% 105%, color-mix(in srgb, var(--t-fixed-glow-ember) 42%, transparent), transparent 70%), radial-gradient(60% 50% at -5% -10%, color-mix(in srgb, var(--t-fixed-glow-slate) 40%, transparent), transparent 70%), ${grain}`,
        }}
      />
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
                  day.v === 1 ? "bg-hero-ink shadow-[0_0_1.125rem_color-mix(in_srgb,var(--t-fixed-glow-ember)_70%,transparent)]" : "bg-white/16",
                )}
                style={{ height: `${Math.round(day.v * 100)}%`, animationDelay: `${i * 45}ms` }}
              />
            </div>
            <span className={cn("text-caption2", day.v === 1 ? "text-hero-ink" : "text-hero-ink2/70")}>{day.d}</span>
          </div>
        ))}
      </div>

      <div className="mt-6 flex items-center gap-3 rounded-lg bg-white/6 p-3 ring-1 ring-white/8 backdrop-blur-sm">
        <span className="grid size-10 place-items-center rounded-full bg-[var(--t-row-amber)] text-subhead font-bold text-white" aria-hidden="true">
          S
        </span>
        <div className="min-w-0 flex-1">
          <p className="truncate text-subhead">Swiggy</p>
          <p className="truncate text-footnote text-hero-ink2">From an HDFC SMS · just now</p>
        </div>
        <p className="tabular text-subhead">−₹412</p>
      </div>
    </figure>
  );
}
