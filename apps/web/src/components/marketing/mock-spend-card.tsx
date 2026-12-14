import { HeroSurface } from "@/components/brand/hero-surface";
import { cn } from "@/lib/utils";

// The Home hero, "Left to spend today", drawn small. Sizes are in em so the
// card scales with the font size of whatever holds it. Sample data, for show.

const DAYS = 30;
const TODAY = 18;

export function MockSpendCard({ className }: { className?: string }) {
  return (
    <HeroSurface tone="home" className={cn("rounded-[1.6em] p-[1.4em]", className)}>
      <p className="text-[0.95em] text-hero-ink2">Left to spend today</p>
      <p className="tabular mt-[0.15em] font-display text-[3.2em] leading-none font-semibold tracking-[-0.03em]">₹840</p>
      <p className="mt-[0.45em] text-[0.85em] text-hero-ink2">of ₹993 a day</p>
      <div className="mt-[1.3em] flex h-[1.5em] gap-[0.18em]">
        {Array.from({ length: DAYS }, (_, i) => (
          <span
            key={i}
            className={cn(
              "flex-1 rounded-full",
              i < TODAY - 1 && "bg-hero-home-bar",
              i === TODAY - 1 && "bg-hero-home-today",
              i >= TODAY && "bg-hero-home-bar/30",
            )}
          />
        ))}
      </div>
      <p className="mt-[0.6em] text-[0.8em] text-hero-ink2">Day {TODAY} of {DAYS}</p>
    </HeroSurface>
  );
}
