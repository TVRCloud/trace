import { type Budget, budgetLevel } from "@trace/shared/budgets";
import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import { CategoryToken } from "@/components/brand/category-token";
import { cn } from "@/lib/utils";

const LEVEL_COLOR: Record<ReturnType<typeof budgetLevel>, string> = {
  ok: "var(--t-row-green)",
  near: "var(--t-row-amber)",
  over: "var(--t-row-red)",
  paused: "var(--t-row-graphite)",
};

const STATUS: Record<ReturnType<typeof budgetLevel>, string> = { ok: "On track", near: "Close to the limit", over: "Over", paused: "Paused" };

/** One budget: spent of limit, a bar with the warning mark, and what's left. "Sending…" while an edit waits for the connection. */
export function BudgetTile({ budget: b, name, category, sending, onOpen }: { budget: Budget; name: string; category?: Category; sending: boolean; onOpen: () => void }) {
  const level = budgetLevel(b);
  const used = b.limit ? Math.round((b.spent / b.limit) * 100) : 0;
  return (
    <button
      type="button"
      onClick={onOpen}
      className={cn("flex flex-col gap-3 rounded-xl bg-card p-4 text-left ring-1 outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40", level === "over" ? "ring-expense/50" : "ring-line2")}
    >
      <span className="flex items-center gap-3">
        <CategoryToken category={category} className="size-10" />
        <span className="min-w-0 flex-1">
          <span className="block truncate text-headline">{name}</span>
          <span className="tabular block text-footnote text-ink2">
            {sending ? "Sending… · " : ""}
            {formatMoney(b.spent, { whole: true })} of {formatMoney(b.limit, { whole: true })}
            {b.carried ? ` (incl. ${formatMoney(b.carried, { whole: true })} carried over)` : ""}
          </span>
        </span>
      </span>
      <span className="relative block h-2 rounded-full bg-card2" role="meter" aria-label={`${name} used`} aria-valuemin={0} aria-valuemax={100} aria-valuenow={Math.min(100, used)}>
        <span className="block h-full rounded-full" style={{ width: `${Math.min(100, used)}%`, backgroundColor: LEVEL_COLOR[level] }} />
        <span className="absolute top-[-0.2rem] h-[0.9rem] w-0.5 rounded-full bg-ink3" style={{ left: `${b.alertPercent}%` }} aria-hidden="true" />
      </span>
      <span className="flex justify-between text-footnote">
        <span className={level === "over" ? "text-expense" : "text-ink2"}>{level === "paused" ? "Paused" : `${used}% used · ${STATUS[level]}`}</span>
        <span className="tabular text-ink">{b.spent > b.limit ? `Over by ${formatMoney(b.spent - b.limit, { whole: true })}` : `${formatMoney(b.limit - b.spent, { whole: true })} left`}</span>
      </span>
    </button>
  );
}
