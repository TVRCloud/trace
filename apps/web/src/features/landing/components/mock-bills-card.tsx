import { Bell } from "lucide-react";
import { cn } from "@/lib/utils";

// Bills and a push reminder, like the notification bell. Sample data, for show.

const bills = [
  { name: "Electricity bill", due: "tomorrow", amount: "₹1,840", soon: true },
  { name: "Mobile recharge", due: "on 20 Dec", amount: "₹299", soon: false },
  { name: "Rent", due: "on 1 Jan", amount: "₹18,000", soon: false },
];

export function MockBillsCard({ className }: { className?: string }) {
  return (
    <div className={cn("space-y-[0.8em]", className)}>
      <div className="flex items-center gap-[0.8em] rounded-[1.2em] bg-toast p-[0.9em] text-[var(--t-on-toast)] shadow-[0_0.8em_2em_-0.8em_rgb(17_17_19/0.5)]">
        <span className="grid size-[2.3em] shrink-0 place-items-center rounded-full bg-white/15">
          <Bell className="size-[1.1em]" />
        </span>
        <div className="min-w-0">
          <p className="text-[0.85em] font-semibold">Electricity bill is due tomorrow</p>
          <p className="text-[0.72em] opacity-75">₹1,840 from your HDFC account</p>
        </div>
      </div>
      <div className="rounded-[1.6em] bg-card p-[1.1em] shadow-[0_0.8em_2em_-0.8em_rgb(17_17_19/0.3)] ring-1 ring-line2">
        <p className="px-[0.2em] text-[1.05em] font-semibold text-ink">Bills</p>
        <ul className="mt-[0.6em] divide-y divide-line2">
          {bills.map((b) => (
            <li key={b.name} className="flex items-center justify-between gap-[0.8em] px-[0.2em] py-[0.7em]">
              <div>
                <p className="text-[0.9em] font-medium text-ink">{b.name}</p>
                <p className={cn("text-[0.72em]", b.soon ? "font-semibold text-link" : "text-ink2")}>Due {b.due}</p>
              </div>
              <p className="tabular text-[0.9em] font-medium text-ink">{b.amount}</p>
            </li>
          ))}
        </ul>
      </div>
    </div>
  );
}
