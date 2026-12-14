import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { addMonths } from "@trace/shared/dates";
import { monthName } from "@trace/shared/transactions";
import { Plus, SlidersHorizontal } from "lucide-react";
import { useNavigate } from "@tanstack/react-router";
import { Suspense, lazy, useEffect, useState } from "react";
import { UnsentDraftPrompt } from "@/components/feedback/unsent-draft-prompt";
import { DetailDialog } from "@/components/layout/detail-dialog";
import { PageHeader } from "@/components/layout/page-header";
import { PeriodStepper } from "@/components/layout/period-stepper";
import { Button } from "@/components/ui/button";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { usePendingWrites } from "@/hooks/use-pending-writes";
import { useToday } from "@/hooks/use-today";
import { useUnsavedGate } from "@/hooks/use-unsaved-gate";
import { categoriesQuery } from "@/lib/categories";
import { planQuery } from "@/lib/money-plan";
import type { BudgetFormValues } from "../utils/budget-form";
import { BudgetForm, type BudgetDialogState, budgetHeading } from "./budget-form";
import { PlanBudgets } from "./plan-budgets";
import { PlanLinks } from "./plan-links";
import { PlanSummary } from "./plan-summary";

// Not visible at first paint: load on first use (design.md 7).
const PlanBreakdownDialog = lazy(() => import("@/components/money-plan/plan-breakdown-dialog").then((m) => ({ default: m.PlanBreakdownDialog })));
const PlanSetupDialog = lazy(() => import("@/components/money-plan/plan-setup-dialog").then((m) => ({ default: m.PlanSetupDialog })));

/**
 * Plan (ADR 0036): the month bar, Left to spend as the hero with its breakdown, the needs / wants / savings split,
 * and the month's budgets (grouped by bucket with the split on). One request: GET /api/plan carries the budgets.
 * Switching months keeps the last month on screen, dimmed, until the next arrives.
 */
export function PlanPage({ openSetup = false }: { openSetup?: boolean }) {
  const today = useToday();
  // The month the person moved to; until then it follows today, so a late-arriving settings zone moves it too.
  const [picked, setMonth] = useState<string | null>(null);
  const month = picked ?? today.slice(0, 7);
  const [dialog, setDialog] = useState<BudgetDialogState>(null);
  const [sheet, setSheet] = useState<"breakdown" | "setup" | null>(openSetup ? "setup" : null);
  const navigate = useNavigate();
  // ?setup=1 can arrive while the page is open (a Settings link): open the sheet when it appears.
  useEffect(() => {
    if (openSetup) setSheet("setup");
  }, [openSetup]);
  // Closing the setup sheet clears ?setup=1, so the same link opens it again later.
  const closeSheet = () => {
    setSheet(null);
    if (openSetup) void navigate({ to: "/plan", search: {}, replace: true });
  };
  const query = useQuery({ ...planQuery(month), placeholderData: keepPreviousData });
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((c) => [c.id, c]));
  const list = query.data?.budgets.budgets ?? [];
  const { creates, pendingIds } = usePendingWrites("budget");
  const waiting = creates.filter((e) => (e.input as { month?: string }).month === month);
  const [y, m] = month.split("-").map(Number);
  const label = `${monthName(m ?? 1)} ${y}`;
  const thisMonth = month === today.slice(0, 7);
  const gate = useUnsavedGate(!!dialog);
  const heroLoading = useDelayedLoading(query.isPending);
  const heading = dialog ? budgetHeading(dialog, dialog.mode === "edit" ? categories.get(dialog.budget.categoryId)?.name : undefined) : null;
  const close = () => setDialog(null);
  const taken = [...list.map((b) => b.categoryId), ...waiting.map((e) => (e.input as { categoryId: string }).categoryId)];
  const add = () => gate.ask(() => setDialog({ mode: "create", month, taken }));

  return (
    <>
      <PageHeader
        title="Plan"
        subtitle="What's left to spend, and your budgets."
        actions={
          <div className="flex flex-wrap items-center gap-2">
            <PeriodStepper label={label} prevLabel="Previous month" nextLabel="Next month" onPrev={() => setMonth(addMonths(month, -1))} onNext={() => setMonth(addMonths(month, 1))} />
            <Button variant="secondary" onClick={() => setSheet("setup")}>
              <SlidersHorizontal /> <span className="max-sm:sr-only">Plan setup</span>
            </Button>
            <Button onClick={add}>
              <Plus /> <span className="max-sm:sr-only">Add budget</span>
            </Button>
          </div>
        }
      />
      <UnsentDraftPrompt draftKey={`budget.new.${month}`} what="budget" open={!!dialog} onRestore={add} />
      <div className="flex flex-col gap-4.5">
        <PlanLinks />
        <PlanSummary
          plan={query.data}
          label={label}
          dimmed={query.isPlaceholderData}
          loading={heroLoading}
          today={today}
          thisMonth={thisMonth}
          onSetUp={() => setSheet("setup")}
          onBreakdown={() => setSheet("breakdown")}
        />
        <PlanBudgets
          query={query}
          month={month}
          list={list}
          categories={categories}
          waiting={waiting}
          pendingIds={pendingIds}
          selectedId={dialog?.mode === "edit" ? dialog.budget.id : undefined}
          onOpen={(budget) => gate.ask(() => setDialog({ mode: "edit", budget }))}
          onFix={(entry) =>
            gate.ask(() => setDialog({ mode: "create", month, taken: list.map((b) => b.categoryId), retry: { key: entry.key, id: entry.entityId ?? "", values: entry.draft as BudgetFormValues } }))
          }
          onAdd={add}
        />
      </div>
      <DetailDialog open={!!dialog} title={heading?.title ?? ""} description={heading?.description} onClose={close} gate={gate} itemKey={dialog ? (dialog.mode === "edit" ? dialog.budget.id : (dialog.retry?.key ?? "new")) : undefined}>
        {dialog ? <BudgetForm state={dialog} onClose={close} onDirtyChange={gate.setUnsaved} /> : null}
      </DetailDialog>
      {sheet ? (
        <Suspense fallback={null}>
          <PlanBreakdownDialog open={sheet === "breakdown"} month={month} onClose={closeSheet} onEdit={() => setSheet("setup")} />
          <PlanSetupDialog open={sheet === "setup"} onClose={closeSheet} />
        </Suspense>
      ) : null}
    </>
  );
}
