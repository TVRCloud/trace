import { cardUsage } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { Meter } from "@/components/ui/meter";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";

const LEVEL_TONE = { low: "ok", mid: "near", high: "over" } as const;

/**
 * How much of a limit is used: bar plus "₹X of ₹Y used" (old GlowBar). Green under 30%. For cards that share a limit
 * pass the line's total owed as a negative `balance` and the number of cards in `across`.
 */
export function CardUsageBar({ balance, limit, compact = false, across = 1 }: { balance: number; limit: number; compact?: boolean; across?: number }) {
  const { mask } = useHideBalance();
  const usage = cardUsage(balance, limit);
  const percent = Math.min(100, Math.round(usage.ratio * 100));
  return (
    <div className="flex flex-col gap-1.5">
      <Meter label="Credit used" value={percent} max={100} tone={LEVEL_TONE[usage.level]} size="sm" valueText={`${percent}% of the limit used`} />
      <p className={cn("flex justify-between gap-3 text-footnote text-ink2", compact && "text-footnote")}>
        <span className="tabular">
          {mask(`${formatMoney(usage.used, { whole: true })} of ${formatMoney(limit, { whole: true })} used`)}{across > 1 ? ` across ${across} cards` : ""}
        </span>
        <span className={cn("tabular", usage.over && "font-semibold text-expense")}>
          {usage.over ? "Over the limit" : mask(`${formatMoney(usage.available, { whole: true })} available`)}
        </span>
      </p>
    </div>
  );
}
