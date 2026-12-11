import type { UseQueryResult } from "@tanstack/react-query";
import { ChevronRight, Split, Target } from "lucide-react";
import { type Budget, monthTotals } from "@trace/shared/budgets";
import type { Category } from "@trace/shared/categories";
import { monthName } from "@trace/shared/transactions";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { EmptyState } from "@/components/feedback/empty-state";
import { PendingWrites } from "@/components/feedback/pending-writes";
import { QueryState } from "@/components/feedback/query-state";
import { SkeletonCard } from "@/components/feedback/skeleton-card";
import { Button } from "@/components/ui/button";
import type { OutboxEntry } from "@/lib/outbox-queue";
import { cn } from "@/lib/utils";
import { BudgetGroups } from "./budget-groups";
import { BudgetTile } from "./budget-tile";
import { SplitCard } from "./split-card";

type Props = {
  query: UseQueryResult<PlanMonth>;
  month: string;
  /** This month's budgets, sorted. */
  list: Budget[];
  categories: ReadonlyMap<string, Category>;
  waiting: OutboxEntry[];
  pendingIds: ReadonlySet<string>;
  running: boolean;
  onOpen: (budget: Budget) => void;
  onFix: (entry: OutboxEntry) => void;
  onAdd: () => void;
  onSetUp: () => void;
};

/**
 * Plan's right column: the split card (or one row offering the split when it's off and there is income), then the
 * month's budgets: grouped by bucket with the split on, a plain list as before with it off. Loading, error and
 * empty come from QueryState.
 */
export function PlanBudgets({ query, month, list, categories, waiting, pendingIds, running, onOpen, onFix, onAdd, onSetUp }: Props) {
  const plan = query.data;
  const m = Number(month.slice(5, 7)) || 1;
  const totals = monthTotals(list);
  const used = totals.limit ? Math.round((totals.spent / totals.limit) * 100) : 0;
  const offerSplit = plan && !plan.split && (plan.income.basis === "set" || plan.income.basis === "average");
  return (
    <div className="flex flex-col gap-4" aria-busy={query.isPlaceholderData}>
      {plan?.split ? (
        <div className={cn("transition-opacity", query.isPlaceholderData && "opacity-60")}>
          <SplitCard split={plan.split} unsorted={plan.spent.unsorted} running={running} onChange={onSetUp} />
        </div>
      ) : offerSplit ? (
        <button type="button" onClick={onSetUp} className="flex items-center gap-3 rounded-xl bg-card p-4 text-left ring-1 ring-line2 outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40">
          <Split className="size-5 text-link" aria-hidden="true" />
          <span className="flex-1 text-body">Split your pay into needs, wants and savings</span>
          <ChevronRight className="size-5 text-ink2" aria-hidden="true" />
        </button>
      ) : null}
      <section aria-labelledby="plan-budgets" className="flex flex-col gap-3">
        <div className="flex items-baseline justify-between gap-3">
          <h2 id="plan-budgets" className="text-headline">
            Budgets
          </h2>
          {list.length ? <span className="tabular text-footnote text-ink2">{used}% used</span> : null}
        </div>
        <PendingWrites entries={waiting} onFix={onFix} />
        <QueryState
          query={query}
          what="load your plan"
          skeleton={
            <div className="flex flex-col gap-3">
              <SkeletonCard label="Loading budgets" lines={2} />
              <SkeletonCard lines={2} />
              <SkeletonCard lines={2} />
            </div>
          }
          isEmpty={(d) => d.budgets.budgets.length === 0 && waiting.length === 0}
          empty={<EmptyState icon={Target} title={`No budgets for ${monthName(m)}`} body="Set a limit for a category and see how much is left as you spend." action={<Button onClick={onAdd}>Add a budget</Button>} />}
        >
          {(data) => (
            <div className={cn("flex flex-col gap-3 transition-opacity", query.isPlaceholderData && "opacity-60")}>
              {data.split ? (
                <BudgetGroups budgets={list} plan={data} categories={categories} pendingIds={pendingIds} onOpen={onOpen} />
              ) : (
                list.map((b) => <BudgetTile key={b.id} budget={b} name={categories.get(b.categoryId)?.name ?? "Category"} category={categories.get(b.categoryId)} sending={pendingIds.has(b.id)} onOpen={() => onOpen(b)} />)
              )}
            </div>
          )}
        </QueryState>
      </section>
    </div>
  );
}
