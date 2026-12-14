import type { UseQueryResult } from "@tanstack/react-query";
import { Plus, Target } from "lucide-react";
import { type Budget, monthTotals, sortBudgets } from "@trace/shared/budgets";
import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { monthName } from "@trace/shared/transactions";
import { EmptyState } from "@/components/feedback/empty-state";
import { PendingWrites } from "@/components/feedback/pending-writes";
import { QueryState } from "@/components/feedback/query-state";
import { Button } from "@/components/ui/button";
import { useHideBalance } from "@/hooks/use-hide-balance";
import type { OutboxEntry } from "@/lib/outbox-queue";
import { cn } from "@/lib/utils";
import { BudgetGroups } from "./budget-groups";
import { BudgetList } from "./budget-list";
import { BudgetsSkeleton } from "./budgets-skeleton";

type Props = {
  query: UseQueryResult<PlanMonth>;
  month: string;
  /** This month's budgets. */
  list: Budget[];
  categories: ReadonlyMap<string, Category>;
  waiting: OutboxEntry[];
  pendingIds: ReadonlySet<string>;
  onOpen: (budget: Budget) => void;
  onFix: (entry: OutboxEntry) => void;
  onAdd: () => void;
};

const money = (p: number) => formatMoney(p, { whole: true });

/**
 * Plan's budgets: one panel across the page. A header with the month's total used, then the budgets as rows with a
 * progress bar each, near or over the limit first; with the split on they sit inside their bucket (each bucket in the
 * same order). Loading, error and empty come from QueryState; empty is one row with the main action, not a tall box.
 */
export function PlanBudgets({ query, month, list, categories, waiting, pendingIds, onOpen, onFix, onAdd }: Props) {
  const { mask } = useHideBalance();
  const m = Number(month.slice(5, 7)) || 1;
  const ordered = sortBudgets(list);
  const totals = monthTotals(list);
  const used = totals.limit ? Math.round((totals.spent / totals.limit) * 100) : 0;
  return (
    <section aria-labelledby="plan-budgets" aria-busy={query.isPlaceholderData} className="flex min-w-0 flex-col gap-4 rounded-lg bg-card p-5 ring-1 ring-line2">
      <div className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1">
        <h2 id="plan-budgets" className="text-headline">
          Budgets
        </h2>
        {list.length ? (
          <p className="tabular text-footnote text-ink2">
            {mask(`${money(totals.spent)} of ${money(totals.limit)}`)} · {used}% used
          </p>
        ) : null}
      </div>
      <PendingWrites entries={waiting} onFix={onFix} />
      <QueryState
        query={query}
        what="load your plan"
        skeleton={
          <>
            <span className="sr-only" role="status">
              Loading budgets
            </span>
            <BudgetsSkeleton />
          </>
        }
        isEmpty={(d) => d.budgets.budgets.length === 0 && waiting.length === 0}
        empty={
          <EmptyState
            layout="inline"
            icon={Target}
            title={`No budgets for ${monthName(m)}`}
            body="Set a limit for a category and see how much is left as you spend."
            action={
              <Button onClick={onAdd}>
                <Plus /> Add a budget
              </Button>
            }
          />
        }
      >
        {(data) => (
          <div className={cn("transition-opacity", query.isPlaceholderData && "opacity-60")}>
            {data.split ? <BudgetGroups budgets={ordered} plan={data} categories={categories} pendingIds={pendingIds} onOpen={onOpen} /> : <BudgetList budgets={ordered} categories={categories} pendingIds={pendingIds} onOpen={onOpen} />}
          </div>
        )}
      </QueryState>
    </section>
  );
}
