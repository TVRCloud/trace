import { useQuery } from "@tanstack/react-query";
import { formatMoney } from "@trace/shared/money";
import { TriangleAlert } from "lucide-react";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { Meter } from "@/components/ui/meter";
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
    <Card className={className} aria-labelledby="week-limit">
      <CardHeader id="week-limit" title="Your weekly amount" />
      <p className={cn("tabular flex items-center gap-1.5 font-display text-title2", over && "text-expense")}>
        {over ? <TriangleAlert className="size-5" aria-hidden="true" /> : null}
        {mask(over ? `${money(-left)} over` : `${money(left)} left`)}
      </p>
      <Meter label="Weekly amount used" value={used} max={100} tone={over ? "over" : "ok"} size="sm" valueText={mask(`${money(spent)} of ${money(limit)}`)} />
      <p className="tabular text-caption text-ink2">
        {mask(`${money(spent)} of ${money(limit)}.`)}
        {current ? " Change it in Plan setup." : ""}
      </p>
    </Card>
  );
}
