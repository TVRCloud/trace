import { useQuery } from "@tanstack/react-query";
import { formatShown, formatWhole, shownLeft } from "@trace/shared/money";
import { TriangleAlert } from "lucide-react";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { Meter } from "@/components/ui/meter";
import { TextLink } from "@/components/ui/text-link";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { settingsQuery } from "@/lib/settings";
import { cn } from "@/lib/utils";

/**
 * The weekly amount the person set in "Change my plan", against what this week came to. The only place it shows (ADR 0037).
 * The running week has a "Change it" link to that field (/plan?setup=weekly). Nothing while settings load or when none is set; a failed settings read just leaves it out (the recap stands alone).
 */
export function WeeklyLimitCard({ spent, current = true, className }: { spent: number; current?: boolean; className?: string }) {
  const { mask } = useHideBalance();
  const limit = useQuery(settingsQuery).data?.weeklyLimit ?? null;
  if (limit === null) return null;
  const left = shownLeft(limit, spent);
  const over = spent > limit;
  const used = Math.min(100, Math.round((spent / limit) * 100));
  return (
    <Card className={className} aria-labelledby="week-limit">
      <CardHeader id="week-limit" title="Your weekly amount" />
      <p className={cn("tabular flex items-center gap-1.5 text-title2", over && "text-expense")}>
        {over ? <TriangleAlert className="size-5" aria-hidden="true" /> : null}
        {mask(over ? `${formatShown(-left)} over` : `${formatShown(left)} left`)}
      </p>
      <Meter label="Weekly amount used" value={used} max={100} tone={over ? "over" : "ok"} size="sm" valueText={mask(`${formatWhole(spent)} of ${formatWhole(limit)}`)} />
      <div className="flex flex-wrap items-center gap-x-1.5">
        <p className="tabular text-footnote text-ink2">{mask(`${formatWhole(spent)} of ${formatWhole(limit)}.`)}</p>
        {current ? (
          <TextLink to="/plan" search={{ setup: "weekly" }} size="footnote" className="pointer-coarse:min-h-11">
            Change it
          </TextLink>
        ) : null}
      </div>
    </Card>
  );
}
