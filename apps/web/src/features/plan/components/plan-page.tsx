import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { addMonths } from "@trace/shared/dates";
import { monthName } from "@trace/shared/transactions";
import { ChevronLeft, ChevronRight, Plus, SlidersHorizontal } from "lucide-react";
import { useNavigate } from "@tanstack/react-router";
import { Suspense, lazy, useEffect, useState } from "react";
import { UnsentDraftPrompt } from "@/components/feedback/unsent-draft-prompt";
import { DetailDialog } from "@/components/layout/detail-dialog";
import { DetailPanel } from "@/components/layout/detail-panel";
import { PageHeader } from "@/components/layout/page-header";
import { Button } from "@/components/ui/button";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { usePendingWrites } from "@/hooks/use-pending-writes";
import { useToday } from "@/hooks/use-today";
import { useUnsavedGate } from "@/hooks/use-unsaved-gate";
import { useWide } from "@/hooks/use-wide";
import { cn } from "@/lib/utils";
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
  const wide = useWide();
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
          <div className="flex gap-2">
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
        <div className="flex flex-wrap items-center justify-between gap-x-4 gap-y-3">
          <div className="flex items-center rounded-full bg-card p-1 ring-1 ring-line2">
            <Button variant="ghost" size="icon-sm" aria-label="Previous month" onClick={() => setMonth(addMonths(month, -1))}>
              <ChevronLeft />
            </Button>
            <span className="min-w-[8.5rem] text-center text-headline" aria-live="polite">
              {label}
            </span>
            <Button variant="ghost" size="icon-sm" aria-label="Next month" onClick={() => setMonth(addMonths(month, 1))}>
              <ChevronRight />
            </Button>
          </div>
          <PlanLinks />
        </div>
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
        {/* With a budget open on a wide window its form sits beside the list, as a direct grid child so it can stick. */}
        <div className={cn("grid grid-cols-1 items-start gap-4.5", wide && dialog && "lg:grid-cols-[minmax(0,7fr)_minmax(0,5fr)]")}>
          <PlanBudgets
            query={query}
            month={month}
            list={list}
            categories={categories}
            waiting={waiting}
            pendingIds={pendingIds}
            onOpen={(budget) => gate.ask(() => setDialog({ mode: "edit", budget }))}
            onFix={(entry) =>
              gate.ask(() => setDialog({ mode: "create", month, taken: list.map((b) => b.categoryId), retry: { key: entry.key, id: entry.entityId ?? "", values: entry.draft as BudgetFormValues } }))
            }
            onAdd={add}
          />
          {wide && dialog && heading ? (
            <DetailPanel title={heading.title} description={heading.description} onClose={close} gate={gate} itemKey={dialog.mode === "edit" ? dialog.budget.id : (dialog.retry?.key ?? "new")}>
              <BudgetForm state={dialog} onClose={close} onDirtyChange={gate.setUnsaved} />
            </DetailPanel>
          ) : null}
        </div>
      </div>
      <DetailDialog open={!wide && !!dialog} title={heading?.title ?? ""} description={heading?.description} onClose={close} gate={gate}>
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
