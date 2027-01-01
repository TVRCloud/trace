import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { addMonths } from "@trace/shared/dates";
import { monthName } from "@trace/shared/transactions";
import { useNavigate } from "@tanstack/react-router";
import { Suspense, lazy, useEffect, useState } from "react";
import { Reserved } from "@/components/feedback/reserved";
import { UnsentDraftPrompt } from "@/components/feedback/unsent-draft-prompt";
import { DetailDialog } from "@/components/layout/detail-dialog";
import { PageHeader } from "@/components/layout/page-header";
import { PeriodStepper } from "@/components/layout/period-stepper";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { usePendingWrites } from "@/hooks/use-pending-writes";
import { useToday } from "@/hooks/use-today";
import { useUnsavedGate } from "@/hooks/use-unsaved-gate";
import { categoriesQuery } from "@/lib/categories";
import { planQuery } from "@/lib/money-plan";
import { cn } from "@/lib/utils";
import type { BudgetFormValues } from "../utils/budget-form";
import { BudgetForm, type BudgetDialogState, budgetHeading } from "./budget-form";
import { PlanBudgets } from "./plan-budgets";
import { BillsCard } from "./bills-card";
import { LookBackCard } from "./look-back-card";
import { PayCard } from "./pay-card";
import { PlanSideSkeleton } from "./plan-side-skeleton";
import { PlanSummary } from "./plan-summary";

// Not visible at first paint: load on first use (design.md 7).
const PlanBreakdownDialog = lazy(() => import("@/components/money-plan/plan-breakdown-dialog").then((m) => ({ default: m.PlanBreakdownDialog })));
const PlanSetupDialog = lazy(() => import("@/components/money-plan/plan-setup-dialog").then((m) => ({ default: m.PlanSetupDialog })));

/**
 * Plan (ADR 0036): the month stepper, Left to spend as the hero with how it was worked out, then the month's budgets
 * (grouped by bucket with the split on) and Look back, beside the bills still due (not for a past month) and where the pay goes
 * (one column on a narrow page: budgets, bills, pay, look back; and on any page when neither card shows). One request: GET /api/plan carries the budgets and the bills.
 * Switching months keeps the last month on screen, dimmed, until the next arrives.
 */
export function PlanPage({ openSetup, openAdd = false }: { openSetup?: 1 | "weekly"; openAdd?: boolean }) {
  const today = useToday();
  // The month the person moved to; until then it follows today, so a late-arriving settings zone moves it too.
  const [picked, setMonth] = useState<string | null>(null);
  const month = picked ?? today.slice(0, 7);
  const [dialog, setDialog] = useState<BudgetDialogState>(null);
  const [sheet, setSheet] = useState<"breakdown" | "setup" | null>(openSetup ? "setup" : null);
  const navigate = useNavigate();
  // ?setup can arrive while the page is open (a Settings link): open the sheet when it appears.
  useEffect(() => {
    if (openSetup) setSheet("setup");
  }, [openSetup]);
  // Closing the setup sheet clears ?setup, so the same link opens it again later.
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
  // Closing the budget form clears ?add=budget, so the same link works again.
  const close = () => {
    setDialog(null);
    if (openAdd) void navigate({ to: "/plan", search: {}, replace: true });
  };
  const taken = [...list.map((b) => b.categoryId), ...waiting.map((e) => (e.input as { categoryId: string }).categoryId)];
  const add = () => gate.ask(() => setDialog({ mode: "create", month, taken }));
  // ?add=budget opens the form once the month's budgets are in, so its category list leaves out the taken ones.
  const ready = !!query.data && !query.isPlaceholderData;
  useEffect(() => {
    if (openAdd && ready) add();
    // Only the link and the data arriving open it; `add` is new on every render.
  }, [openAdd, ready]);
  const plan = query.data;
  const planThisMonth = plan?.month === today.slice(0, 7);
  const dim = cn("transition-opacity", query.isPlaceholderData && "opacity-60");
  // A past month's plan has no bills still due, and an unrecorded one no pay to split: then there is no right column.
  const showBills = !!plan && plan.month >= today.slice(0, 7);
  const showPay = !!plan && plan.leftToSpend !== null;
  const side = plan ? showBills || showPay : query.isPending;

  return (
    <>
      <PageHeader money title="Plan" wide actions={<PeriodStepper label={label} prevLabel="Previous month" nextLabel="Next month" onPrev={() => setMonth(addMonths(month, -1))} onNext={() => setMonth(addMonths(month, 1))} />} />
      <UnsentDraftPrompt draftKey={`budget.new.${month}`} what="budget" open={!!dialog} onRestore={add} />
      <div className="@container flex flex-col gap-4.5">
        <PlanSummary
          plan={plan}
          categories={categories}
          label={label}
          dimmed={query.isPlaceholderData}
          loading={heroLoading}
          today={today}
          thisMonth={thisMonth}
          onSetUp={() => setSheet("setup")}
          onBreakdown={() => setSheet("breakdown")}
        />
        {/* DOM order is the phone's order. Wide: budgets and look back on the left, bills and pay on the right, the spare height under look back. */}
        <div className={cn("grid grid-cols-[minmax(0,1fr)] items-start gap-4.5", side && "@3xl:grid-cols-[minmax(0,3fr)_minmax(0,2fr)] @3xl:grid-rows-[auto_1fr]")}>
          <div className={cn("min-w-0", side && "@3xl:col-start-1 @3xl:row-start-1")}>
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
          {side ? (
            <div className="flex min-w-0 flex-col gap-4.5 @3xl:col-start-2 @3xl:row-span-2 @3xl:row-start-1">
              {plan ? (
                <>
                  {showBills ? (
                    <div aria-busy={query.isPlaceholderData} className={dim}>
                      <BillsCard plan={plan} categories={categories} today={today} />
                    </div>
                  ) : null}
                  {showPay ? (
                    <div aria-busy={query.isPlaceholderData} className={dim}>
                      <PayCard plan={plan} thisMonth={planThisMonth} onSetUp={() => setSheet("setup")} />
                    </div>
                  ) : null}
                </>
              ) : (
                <Reserved visible={heroLoading}>
                  <PlanSideSkeleton />
                </Reserved>
              )}
            </div>
          ) : null}
          <LookBackCard className={side ? "@3xl:col-start-1 @3xl:row-start-2" : undefined} />
        </div>
      </div>
      <DetailDialog open={!!dialog} title={heading?.title ?? ""} description={heading?.description} onClose={close} gate={gate} itemKey={dialog ? (dialog.mode === "edit" ? dialog.budget.id : (dialog.retry?.key ?? "new")) : undefined}>
        {dialog ? <BudgetForm state={dialog} onClose={close} onDirtyChange={gate.setUnsaved} /> : null}
      </DetailDialog>
      {sheet ? (
        <Suspense fallback={null}>
          <PlanBreakdownDialog open={sheet === "breakdown"} month={month} onClose={closeSheet} onEdit={() => setSheet("setup")} />
          <PlanSetupDialog open={sheet === "setup"} focus={openSetup === "weekly" ? "weekly" : undefined} onClose={closeSheet} />
        </Suspense>
      ) : null}
    </>
  );
}
