import { type Budget, budgetLevel } from "@trace/shared/budgets";
import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import { CategoryToken } from "@/components/brand/category-token";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";

const LEVEL_COLOR: Record<ReturnType<typeof budgetLevel>, string> = {
  ok: "var(--t-row-green)",
  near: "var(--t-row-amber)",
  over: "var(--t-row-red)",
  paused: "var(--t-row-graphite)",
};

const STATUS: Record<ReturnType<typeof budgetLevel>, string> = { ok: "On track", near: "Close to the limit", over: "Over", paused: "Paused" };

const money = (p: number) => formatMoney(p, { whole: true });

/**
 * One budget as a row of the Plan list: the category, spent of limit, what is left, a bar with the warning mark, and a
 * status in words. The whole row opens it. "Sending…" while an edit waits for the connection.
 */
export function BudgetRow({ budget: b, name, category, sending, onOpen }: { budget: Budget; name: string; category?: Category; sending: boolean; onOpen: () => void }) {
  const { mask } = useHideBalance();
  const level = budgetLevel(b);
  const used = b.limit ? Math.round((b.spent / b.limit) * 100) : 0;
  const over = b.spent > b.limit;
  return (
    <button type="button" onClick={onOpen} className="flex w-full flex-col gap-2.5 rounded-md px-3 py-3 text-left outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40">
      <span className="flex items-center gap-3">
        <CategoryToken category={category} className="size-9" />
        <span className="min-w-0 flex-1">
          <span className="block truncate text-subhead">{name}</span>
          <span className="tabular block text-footnote text-ink2">
            {sending ? "Sending… · " : ""}
            {mask(`${money(b.spent)} of ${money(b.limit)}`)}
            {b.carried ? mask(` (incl. ${money(b.carried)} carried over)`) : ""}
          </span>
        </span>
        <span className={cn("tabular shrink-0 text-right text-subhead", over && "text-expense")}>{mask(over ? `Over by ${money(b.spent - b.limit)}` : `${money(b.limit - b.spent)} left`)}</span>
      </span>
      <span className="relative block h-2 rounded-full bg-card2" role="meter" aria-label={`${name} used`} aria-valuemin={0} aria-valuemax={100} aria-valuenow={Math.min(100, used)}>
        <span className="block h-full rounded-full" style={{ width: `${Math.min(100, used)}%`, backgroundColor: LEVEL_COLOR[level] }} />
        <span className="absolute top-[-0.2rem] h-[0.9rem] w-0.5 rounded-full bg-ink3" style={{ left: `${b.alertPercent}%` }} aria-hidden="true" />
      </span>
      <span className={cn("text-footnote", level === "over" ? "text-expense" : "text-ink2")}>{level === "paused" ? "Paused" : `${used}% used · ${STATUS[level]}`}</span>
    </button>
  );
}
