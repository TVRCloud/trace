import { type Budget, budgetLevel } from "@trace/shared/budgets";
import type { Category } from "@trace/shared/categories";
import { formatShown, formatWhole, shownLeft } from "@trace/shared/money";
import { CategoryToken } from "@/components/brand/category-token";
import { ListRow } from "@/components/layout/list-row";
import { Meter } from "@/components/ui/meter";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";

const STATUS: Record<ReturnType<typeof budgetLevel>, string> = { ok: "On track", near: "Close to the limit", over: "Over", paused: "Paused" };

/**
 * One budget as a `ListRow` of the Plan list: the category, spent of limit, what is left, a bar with the warning mark, and a
 * status in words. The whole row opens it. "Sending…" while an edit waits for the connection.
 */
export function BudgetRow({ budget: b, name, category, sending, selected = false, onOpen }: { budget: Budget; name: string; category?: Category; sending: boolean; selected?: boolean; onOpen: () => void }) {
  const { mask } = useHideBalance();
  const level = budgetLevel(b);
  const used = b.limit ? Math.round((b.spent / b.limit) * 100) : 0;
  const over = b.spent > b.limit;
  return (
    <ListRow
      leading={<CategoryToken category={category} className="size-10" />}
      title={name}
      subtitle={
        <span className="tabular">
          {sending ? "Sending… · " : ""}
          {mask(`${formatWhole(b.spent)} of ${formatWhole(b.limit)}${b.carried ? ` (incl. ${formatWhole(b.carried)} carried over)` : ""}`)}
        </span>
      }
      amount={{ text: over ? `Over by ${formatShown(-shownLeft(b.limit, b.spent))}` : `${formatShown(shownLeft(b.limit, b.spent))} left`, tone: over ? "expense" : "ink" }}
      selected={selected}
      onClick={onOpen}
      footer={
        <span className="flex flex-col gap-2.5">
          <Meter label={`${name} used`} value={Math.min(100, used)} max={100} tone={level === "paused" ? "ok" : level} color={level === "paused" ? "var(--t-row-graphite)" : undefined} marker={b.alertPercent} />
          <span className={cn("text-footnote", level === "over" ? "text-expense" : "text-ink2")}>{level === "paused" ? "Paused" : `${used}% used · ${STATUS[level]}`}</span>
        </span>
      }
    />
  );
}
