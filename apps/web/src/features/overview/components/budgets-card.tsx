import { Link } from "@tanstack/react-router";
import type { Budget } from "@trace/shared/budgets";
import type { Category } from "@trace/shared/categories";
import { formatWhole } from "@trace/shared/money";
import { Plus, Wallet } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { CATEGORY_ICON_COMPONENTS } from "@/components/brand/category-token";
import { Panel, PanelHeader } from "@/components/layout/panel";
import { PanelSkeleton, PanelState, TitleBone } from "@/components/layout/panel-state";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import { type BudgetTone, budgetView, homeBudgets } from "../utils/budget-status";
import type { PlanRead } from "../types";

const SHOWN = 4;
const TAG: Record<BudgetTone, string> = { good: "bg-income/10 text-income", warn: "bg-amber/10 text-amber", bad: "bg-expense/10 text-expense", quiet: "bg-card2 text-ink2" };

export function BudgetsSkeleton() {
  return (
    <PanelSkeleton label="Loading your budgets">
      <TitleBone />
      {[0, 1, 2].map((i) => (
        <Skeleton key={i} className="h-12" />
      ))}
    </PanelSkeleton>
  );
}

/**
 * "Budgets": this month's budgets, the most used first, each with its status tag (On track, Almost there, Over,
 * Paused), what is left, what was spent of the limit and a bar. They come from the month's plan. With none, an invitation.
 */
export function BudgetsCard({ plan, categories }: { plan: PlanRead; categories: Map<string, Category> }) {
  return (
    <PanelState query={plan} what="load your budgets" skeleton={<BudgetsSkeleton />}>
      {(data) => <BudgetsList budgets={data.budgets.budgets} categories={categories} />}
    </PanelState>
  );
}

function BudgetsList({ budgets, categories }: { budgets: Budget[]; categories: Map<string, Category> }) {
  const { mask } = useHideBalance();
  const { shown, total } = homeBudgets(budgets, SHOWN);
  return (
    <Panel as="article" aria-labelledby="home-budgets" className="flex flex-col">
      <PanelHeader
        id="home-budgets"
        title="Budgets"
        count={total || undefined}
        action={
          <Link to="/plan" search={{ add: "budget" }} className="inline-flex items-center gap-1 rounded-full bg-well px-3 py-1.5 text-caption2 font-bold text-ink ring-1 ring-line2 outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40 pointer-coarse:min-h-11">
            <Plus className="size-3.5" aria-hidden="true" />
            New budget
          </Link>
        }
      />
      {shown.length === 0 ? (
        <div className="my-auto pt-2">
          <EmptyState
            layout="bare"
            icon={Wallet}
            title="No budgets yet"
            body="Set a monthly limit for a category and it shows here."
            action={
              <Button asChild size="sm" variant="outline">
                <Link to="/plan" search={{ add: "budget" }}>
                  New budget
                </Link>
              </Button>
            }
          />
        </div>
      ) : (
        <ul className="mt-4.5 flex flex-col gap-4">
          {shown.map((b) => {
            const v = budgetView(b, formatWhole);
            const category = categories.get(v.categoryId);
            const Icon = CATEGORY_ICON_COMPONENTS[category?.icon ?? "tag"];
            const warm = v.status.tone === "warn";
            return (
              <li key={v.id}>
                <Link to="/plan" className="block rounded-sm outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
                  <span className="flex items-center gap-3">
                    <span aria-hidden="true" className={cn("grid size-9 shrink-0 place-items-center rounded-sm [&_svg]:size-[1.125rem]", warm ? "bg-gradient-to-br from-ember-start to-hero text-on-hero" : "bg-card2 text-ink2 ring-1 ring-line2")}>
                      <Icon strokeWidth={2} />
                    </span>
                    <span className="min-w-0 flex-1">
                      <span className="flex items-center gap-1.5 text-footnote font-extrabold text-ink">
                        <span className="truncate">{category?.name ?? "Category"}</span>
                        <span className={cn("shrink-0 rounded-md px-1.5 py-px text-caption2 font-bold", TAG[v.status.tone])}>{v.status.label}</span>
                      </span>
                      <span className="block truncate text-caption2 text-ink2">{mask(v.note)}</span>
                    </span>
                    <span className="shrink-0 text-right">
                      <span className="tabular block font-display text-footnote font-extrabold text-ink">{mask(formatWhole(v.spent))}</span>
                      <span className="tabular block text-caption2 text-ink2">
                        of {mask(formatWhole(v.limit))} · {v.percent}%
                      </span>
                    </span>
                  </span>
                  <span role="img" aria-label={`${v.percent}% used`} className="mt-2.5 block h-1.5 rounded-full bg-card2">
                    <span className={cn("block h-full rounded-full", v.status.tone === "bad" ? "bg-expense" : warm ? "bg-gradient-to-r from-hero to-ember-start" : "bg-ink")} style={{ width: `${v.fill}%` }} />
                  </span>
                </Link>
              </li>
            );
          })}
        </ul>
      )}
    </Panel>
  );
}
