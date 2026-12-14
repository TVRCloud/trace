import { useQuery } from "@tanstack/react-query";
import { formatMoney } from "@trace/shared/money";
import { TriangleAlert } from "lucide-react";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { settingsQuery } from "@/lib/settings";
import { cn } from "@/lib/utils";

const money = (p: number) => formatMoney(p, { whole: true });

/**
 * The weekly amount the person set in Plan setup, against what this week came to. The only place it shows (ADR 0037).
 * Nothing while settings load or when none is set; a failed settings read just leaves it out (the recap stands alone).
 */
export function WeeklyLimitCard({ spent, current = true, className }: { spent: number; current?: boolean; className?: string }) {
  const { mask } = useHideBalance();
  const limit = useQuery(settingsQuery).data?.weeklyLimit ?? null;
  if (limit === null) return null;
  const left = limit - spent;
  const over = left < 0;
  const used = Math.min(100, Math.round((spent / limit) * 100));
  return (
    <section className={cn("flex flex-col gap-2 rounded-lg bg-card p-5 ring-1 ring-line2", className)} aria-labelledby="week-limit">
      <h2 id="week-limit" className="text-headline">
        Your weekly amount
      </h2>
      <p className={cn("tabular flex items-center gap-1.5 font-display text-title2", over && "text-expense")}>
        {over ? <TriangleAlert className="size-5" aria-hidden="true" /> : null}
        {mask(over ? `${money(-left)} over` : `${money(left)} left`)}
      </p>
      <div role="progressbar" aria-label="Weekly amount used" aria-valuemin={0} aria-valuemax={100} aria-valuenow={used} className="h-1.5 overflow-hidden rounded-full bg-card2">
        <div className={cn("h-full rounded-full", over ? "bg-expense" : "bg-link")} style={{ width: `${used}%` }} />
      </div>
      <p className="tabular text-caption text-ink2">
        {mask(`${money(spent)} of ${money(limit)}.`)}
        {current ? " Change it in Plan setup." : ""}
      </p>
    </section>
  );
}
