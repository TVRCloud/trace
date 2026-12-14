import { formatMoney } from "@trace/shared/money";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import { monthFigures } from "../utils/month-aside";

function Figure({ label, value, tone }: { label: string; value: string; tone?: "income" }) {
  return (
    <div className="min-w-0">
      <dt className="text-footnote text-ink2">{label}</dt>
      <dd className={cn("tabular truncate text-title3", tone === "income" && "text-income")}>{value}</dd>
    </div>
  );
}

/** The month as three figures, label over number: spent, came in, and the difference (what is left of what came in). */
export function MonthFigures({ month }: { month: { spent: number; income: number } }) {
  const { mask } = useHideBalance();
  const f = monthFigures(month);
  const whole = (p: number) => mask(formatMoney(p, { whole: true }));
  return (
    <dl className="grid grid-cols-2 gap-x-4 gap-y-3">
      <Figure label="Spent" value={whole(f.spent)} />
      <Figure label="Came in" value={whole(f.income)} tone="income" />
      <div className="col-span-full min-w-0 border-t border-line2 pt-3">
        <Figure label={f.difference >= 0 ? "Left of what came in" : "Over what came in"} value={whole(f.difference)} />
      </div>
    </dl>
  );
}
