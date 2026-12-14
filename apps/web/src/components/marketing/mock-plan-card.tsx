import { HeroSurface } from "@/components/brand/hero-surface";
import { cn } from "@/lib/utils";

// The Plan split on the sea-green wash: needs, wants and savings, each bar
// showing how much of its share is used. Sample data, for show.

const bars = [
  { name: "Needs", amount: "₹24,300 of ₹31,000", pct: 78, fill: "bg-hero-plan-link" },
  { name: "Wants", amount: "₹9,800 of ₹18,600", pct: 53, fill: "bg-hero-plan-bar" },
  { name: "Saved", amount: "₹12,400 of ₹12,400", pct: 100, fill: "bg-income" },
];

export function MockPlanCard({ className }: { className?: string }) {
  return (
    <HeroSurface tone="plan" className={cn("rounded-[1.6em] p-[1.3em]", className)}>
      <p className="text-[0.95em] font-semibold">Your plan</p>
      <ul className="mt-[0.9em] space-y-[0.85em]">
        {bars.map((b) => (
          <li key={b.name}>
            <div className="flex items-baseline justify-between gap-[0.5em] text-[0.78em]">
              <span className="font-semibold">{b.name}</span>
              <span className="tabular text-hero-ink2">{b.amount}</span>
            </div>
            <div className="mt-[0.3em] h-[0.6em] overflow-hidden rounded-full bg-hero-plan-bar/25">
              <div className={cn("h-full rounded-full", b.fill)} style={{ width: `${b.pct}%` }} />
            </div>
          </li>
        ))}
      </ul>
    </HeroSurface>
  );
}
