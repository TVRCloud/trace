import { TrendingDown } from "lucide-react";
import { cn } from "@/lib/utils";

// The weekly recap: spending per day and how the week compares. Sample data, for show.

const days = [
  { d: "M", v: 0.42 },
  { d: "T", v: 0.68 },
  { d: "W", v: 0.3 },
  { d: "T", v: 0.88 },
  { d: "F", v: 0.55 },
  { d: "S", v: 1 },
  { d: "S", v: 0.24 },
];

export function MockRecapCard({ className }: { className?: string }) {
  return (
    <div className={cn("rounded-[1.6em] bg-card p-[1.3em] shadow-[0_0.8em_2em_-0.8em_rgb(17_17_19/0.3)] ring-1 ring-line2", className)}>
      <p className="text-[0.85em] text-ink2">Your week</p>
      <p className="tabular mt-[0.1em] font-display text-[2.4em] leading-none font-semibold tracking-[-0.03em] text-ink">₹8,420</p>
      <p className="mt-[0.5em] flex items-center gap-[0.4em] text-[0.8em] text-ink2">
        <TrendingDown className="size-[1.2em] text-income" />
        ₹1,230 less than last week
      </p>
      <div className="mt-[1.1em] flex h-[7em] gap-[0.5em]">
        {days.map((day, i) => (
          <div key={i} className="flex h-full flex-1 flex-col items-center gap-[0.35em]">
            <div className="flex w-full flex-1 items-end">
              <div className={cn("w-full rounded-[0.3em]", i === 5 ? "bg-hero" : "bg-hero-bar/70")} style={{ height: `${day.v * 100}%` }} />
            </div>
            <span className="text-[0.7em] text-ink2">{day.d}</span>
          </div>
        ))}
      </div>
    </div>
  );
}
