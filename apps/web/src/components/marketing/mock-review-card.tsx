import { Zap } from "lucide-react";
import { cn } from "@/lib/utils";

// The Review list: payments captured from bank SMS wait for a check, with
// small status pills. Sample data, for show.

type Row = { icon: string; name: string; note: string; amount: string; pill: string; pillClass: string; dot: string };

const rows: Row[] = [
  { icon: "S", name: "Swiggy", note: "Captured from SMS", amount: "−₹349", pill: "Review", pillClass: "bg-warning text-on-warning", dot: "bg-[var(--t-row-amber)]" },
  { icon: "S", name: "Salary", note: "Confirmed", amount: "+₹62,000", pill: "Done", pillClass: "bg-income/15 text-income", dot: "bg-[var(--t-row-green)]" },
  { icon: "", name: "Electricity bill", note: "Due tomorrow", amount: "₹1,840", pill: "Due", pillClass: "bg-card2 text-ink2", dot: "bg-[var(--t-row-blue)]" },
];

export function MockReviewCard({ className }: { className?: string }) {
  return (
    <div className={cn("rounded-[1.6em] bg-card p-[1.1em] shadow-[0_0.8em_2em_-0.8em_rgb(17_17_19/0.3)] ring-1 ring-line2", className)}>
      <div className="flex items-baseline justify-between px-[0.2em]">
        <p className="text-[1.05em] font-semibold text-ink">Review</p>
        <p className="text-[0.75em] text-ink2">Captured from bank SMS</p>
      </div>
      <ul className="mt-[0.7em] space-y-[0.45em]">
        {rows.map((r) => (
          <li key={r.name} className="flex items-center gap-[0.7em] rounded-[1em] bg-card2/60 p-[0.6em]">
            <span className={cn("grid size-[2.3em] shrink-0 place-items-center rounded-full text-[0.9em] font-semibold text-white", r.dot)}>
              {r.icon || <Zap className="size-[1.1em]" />}
            </span>
            <div className="min-w-0 flex-1">
              <p className="truncate text-[0.9em] font-medium text-ink">{r.name}</p>
              <p className="truncate text-[0.72em] text-ink2">{r.note}</p>
            </div>
            <div className="text-right">
              <p className="tabular text-[0.9em] font-medium text-ink">{r.amount}</p>
              <span className={cn("mt-[0.15em] inline-block rounded-full px-[0.6em] py-[0.05em] text-[0.65em] font-semibold", r.pillClass)}>{r.pill}</span>
            </div>
          </li>
        ))}
      </ul>
    </div>
  );
}
