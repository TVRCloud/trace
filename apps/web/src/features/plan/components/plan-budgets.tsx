import type { UseQueryResult } from "@tanstack/react-query";
import { ChartPie, Plus } from "lucide-react";
import { type Budget, monthTotals, sortBudgets } from "@trace/shared/budgets";
import type { Category } from "@trace/shared/categories";
import { formatWhole } from "@trace/shared/money";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { monthName } from "@trace/shared/transactions";
import { EmptyState } from "@/components/feedback/empty-state";
import { PendingWrites } from "@/components/feedback/pending-writes";
import { QueryState } from "@/components/feedback/query-state";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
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
  /** The budget whose sheet is open. */
  selectedId?: string;
  onOpen: (budget: Budget) => void;
  onFix: (entry: OutboxEntry) => void;
  onAdd: () => void;
};

/**
 * Plan's budgets: a card with "Add a budget" in its header (the one door, empty or not), the month's total used, then the budgets as rows with a
 * progress bar each, near or over the limit first; with the split on they sit inside their bucket (each bucket in the
 * same order). Loading, error and empty come from QueryState; empty is one row, not a tall box.
 */
export function PlanBudgets({ query, month, list, categories, waiting, pendingIds, selectedId, onOpen, onFix, onAdd }: Props) {
  const { mask } = useHideBalance();
  const m = Number(month.slice(5, 7)) || 1;
  const ordered = sortBudgets(list);
  const totals = monthTotals(list);
  const used = totals.limit ? Math.round((totals.spent / totals.limit) * 100) : 0;
  return (
    <Card aria-labelledby="plan-budgets" aria-busy={query.isPlaceholderData}>
      <CardHeader
        id="plan-budgets"
        title="Budgets"
        action={
          <Button variant="secondary" onClick={onAdd}>
            <Plus aria-hidden="true" /> Add a budget
          </Button>
        }
      />
      {list.length ? (
        <p className="tabular text-footnote text-ink2">
          {mask(`${formatWhole(totals.spent)} of ${formatWhole(totals.limit)}`)} · {used}% used
        </p>
      ) : null}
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
            icon={ChartPie}
            title={`No budgets for ${monthName(m)}`}
            body="Set a limit for a category and see how much is left as you spend."
          />
        }
      >
        {(data) => (
          <div className={cn("transition-opacity", query.isPlaceholderData && "opacity-60")}>
            {data.split ? <BudgetGroups budgets={ordered} plan={data} categories={categories} pendingIds={pendingIds} selectedId={selectedId} onOpen={onOpen} /> : <BudgetList budgets={ordered} categories={categories} pendingIds={pendingIds} selectedId={selectedId} onOpen={onOpen} />}
          </div>
        )}
      </QueryState>
    </Card>
  );
}
