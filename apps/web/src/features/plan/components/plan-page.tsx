import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { localDate } from "@trace/shared/accounts";
import { sortBudgets } from "@trace/shared/budgets";
import { addMonths } from "@trace/shared/dates";
import { monthName } from "@trace/shared/transactions";
import { ChevronLeft, ChevronRight, Plus, Target } from "lucide-react";
import { useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { PendingWrites } from "@/components/feedback/pending-writes";
import { QueryState } from "@/components/feedback/query-state";
import { SkeletonCard } from "@/components/feedback/skeleton-card";
import { SkeletonHero } from "@/components/feedback/skeleton-hero";
import { DetailDialog } from "@/components/layout/detail-dialog";
import { DetailPanel } from "@/components/layout/detail-panel";
import { PageHeader } from "@/components/layout/page-header";
import { Button } from "@/components/ui/button";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { usePendingWrites } from "@/hooks/use-pending-writes";
import { useUnsavedGate } from "@/hooks/use-unsaved-gate";
import { useWide } from "@/hooks/use-wide";
import { categoriesQuery } from "@/lib/categories";
import { cn } from "@/lib/utils";
import { budgetsQuery } from "../api/budgets-api";
import type { BudgetFormValues } from "../utils/budget-form";
import { BudgetForm, type BudgetDialogState, budgetHeading } from "./budget-form";
import { BudgetTile } from "./budget-tile";
import { PlanHero } from "./plan-hero";
import { PlanLinks } from "./plan-links";

/**
 * Plan (old Plan → Budgets): month bar, the ring hero with what's left and a
 * daily pace, then a tile per budget sorted by how much is used, and the
 * other plans to come. The hero is drawn only from loaded data (never zeros
 * while loading or after a failure); switching months keeps the last month on
 * screen, dimmed, until the next arrives.
 */
export function PlanPage() {
  const today = localDate();
  const [month, setMonth] = useState(today.slice(0, 7));
  const [dialog, setDialog] = useState<BudgetDialogState>(null);
  const query = useQuery({ ...budgetsQuery(month), placeholderData: keepPreviousData });
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((c) => [c.id, c]));
  const list = sortBudgets(query.data?.budgets ?? []);
  const { creates, pendingIds } = usePendingWrites("budget");
  const waiting = creates.filter((e) => (e.input as { month?: string }).month === month);
  const [y, m] = month.split("-").map(Number);
  const label = `${monthName(m ?? 1)} ${y}`;
  const wide = useWide();
  const gate = useUnsavedGate(!!dialog);
  const heroLoading = useDelayedLoading(query.isPending);
  const heading = dialog ? budgetHeading(dialog, dialog.mode === "edit" ? categories.get(dialog.budget.categoryId)?.name : undefined) : null;
  const close = () => setDialog(null);
  const taken = [...list.map((b) => b.categoryId), ...waiting.map((e) => (e.input as { categoryId: string }).categoryId)];
  const add = () => gate.ask(() => setDialog({ mode: "create", month, taken }));

  return (
    <>
      <PageHeader title="Plan" subtitle="Monthly limits by category." actions={<Button onClick={add}><Plus /> <span className="max-sm:sr-only">Add budget</span></Button>} />
      <div className="grid grid-cols-1 items-start gap-4 lg:grid-cols-[minmax(0,2fr)_minmax(0,3fr)]">
        {/* The panel is a direct grid child: inside a wrapper as tall as itself it would never stick. */}
        {wide && dialog && heading ? (
          <DetailPanel title={heading.title} description={heading.description} onClose={close} gate={gate} itemKey={dialog.mode === "edit" ? dialog.budget.id : (dialog.retry?.key ?? "new")}>
            <BudgetForm state={dialog} onClose={close} onDirtyChange={gate.setUnsaved} />
          </DetailPanel>
        ) : (
          <div className="flex flex-col gap-4">
            <div className="flex items-center justify-between rounded-full bg-card p-1 ring-1 ring-line2">
              <Button variant="ghost" size="icon-sm" aria-label="Previous month" onClick={() => setMonth(addMonths(month, -1))}>
                <ChevronLeft />
              </Button>
              <span className="text-headline">{label}</span>
              <Button variant="ghost" size="icon-sm" aria-label="Next month" onClick={() => setMonth(addMonths(month, 1))}>
                <ChevronRight />
              </Button>
            </div>
            {query.data ? (
              <div className={cn("transition-opacity", query.isPlaceholderData && "opacity-60")}>
                <PlanHero data={query.data} today={today} />
              </div>
            ) : heroLoading ? (
              <SkeletonHero label="Loading this month" />
            ) : null}
            <PlanLinks />
          </div>
        )}

        <div className="flex flex-col gap-3" aria-busy={query.isPlaceholderData}>
          <PendingWrites
            entries={waiting}
            onFix={(entry) =>
              gate.ask(() => setDialog({ mode: "create", month, taken: list.map((b) => b.categoryId), retry: { key: entry.key, id: entry.entityId ?? "", values: entry.draft as BudgetFormValues } }))
            }
          />
          <QueryState
            query={query}
            what="load your budgets"
            skeleton={
              <div className="flex flex-col gap-3">
                <SkeletonCard label="Loading budgets" lines={2} />
                <SkeletonCard lines={2} />
                <SkeletonCard lines={2} />
              </div>
            }
            isEmpty={(d) => d.budgets.length === 0 && waiting.length === 0}
            empty={<EmptyState icon={Target} title={`No budgets for ${monthName(m ?? 1)}`} body="Set a limit for a category and see how much is left as you spend." action={<Button onClick={add}>Add a budget</Button>} />}
          >
            {() => (
              <div className={cn("flex flex-col gap-3 transition-opacity", query.isPlaceholderData && "opacity-60")}>
                {list.map((b) => (
                  <BudgetTile
                    key={b.id}
                    budget={b}
                    name={categories.get(b.categoryId)?.name ?? "Category"}
                    category={categories.get(b.categoryId)}
                    sending={pendingIds.has(b.id)}
                    onOpen={() => gate.ask(() => setDialog({ mode: "edit", budget: b }))}
                  />
                ))}
              </div>
            )}
          </QueryState>
        </div>
      </div>
      <DetailDialog open={!wide && !!dialog} title={heading?.title ?? ""} description={heading?.description} onClose={close} gate={gate}>
        {dialog ? <BudgetForm state={dialog} onClose={close} onDirtyChange={gate.setUnsaved} /> : null}
      </DetailDialog>
    </>
  );
}
