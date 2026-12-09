import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { localDate } from "@trace/shared/accounts";
import { type Budget, budgetLevel, dailyPace, monthTotals, sortBudgets } from "@trace/shared/budgets";
import { addMonths, daysBetween, daysInMonth } from "@trace/shared/dates";
import { formatMoney } from "@trace/shared/money";
import { monthName } from "@trace/shared/transactions";
import { CalendarClock, ChevronLeft, ChevronRight, HandCoins, PiggyBank, Plus, Target } from "lucide-react";
import { useState } from "react";
import { CategoryToken } from "@/components/brand/category-token";
import { EmptyState } from "@/components/feedback/empty-state";
import { InlineMessage } from "@/components/feedback/inline-message";
import { PageHeader } from "@/components/layout/page-header";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { categoriesQuery } from "@/lib/categories";
import { cn } from "@/lib/utils";
import { budgetsQuery } from "../api/budgets-api";
import { DetailDialog } from "@/components/layout/detail-dialog";
import { DetailPanel } from "@/components/layout/detail-panel";
import { useUnsavedGate } from "@/hooks/use-unsaved-gate";
import { useWide } from "@/hooks/use-wide";
import { BudgetForm, type BudgetDialogState, budgetHeading } from "./budget-form";
import { BudgetRing, LEVEL_COLOR } from "./budget-ring";

const STATUS: Record<ReturnType<typeof budgetLevel>, string> = { ok: "On track", near: "Close to the limit", over: "Over", paused: "Paused" };

/**
 * Plan (old Plan → Budgets): month bar, the ring hero with what's left and a
 * daily pace, then a tile per budget sorted by how much is used, and the
 * other plans to come.
 */
export function PlanPage() {
  const today = localDate();
  const [month, setMonth] = useState(today.slice(0, 7));
  const [dialog, setDialog] = useState<BudgetDialogState>(null);
  const query = useQuery(budgetsQuery(month));
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((c) => [c.id, c]));
  const list = sortBudgets(query.data?.budgets ?? []);
  const totals = monthTotals(list);
  const [y, m] = month.split("-").map(Number);
  const label = `${monthName(m ?? 1)} ${y}`;
  const thisMonth = month === today.slice(0, 7);
  const daysLeft = thisMonth ? daysBetween(today, `${month}-${String(daysInMonth(`${month}-01`)).padStart(2, "0")}`) : 0;
  const pace = thisMonth ? dailyPace(totals.left, daysLeft) : null;
  const wide = useWide();
  const gate = useUnsavedGate(!!dialog);
  const heading = dialog ? budgetHeading(dialog, dialog.mode === "edit" ? categories.get(dialog.budget.categoryId)?.name : undefined) : null;
  const close = () => setDialog(null);
  const add = () => gate.ask(() => setDialog({ mode: "create", month, taken: list.map((b) => b.categoryId) }));

  return (
    <>
      <PageHeader title="Plan" subtitle="Monthly limits by category." actions={<Button onClick={add}><Plus /> <span className="max-sm:sr-only">Add budget</span></Button>} />
      <div className="grid grid-cols-1 items-start gap-4 lg:grid-cols-[minmax(0,2fr)_minmax(0,3fr)]">
        <div className="flex flex-col gap-4">
          {wide && dialog && heading ? (
            <DetailPanel title={heading.title} description={heading.description} onClose={close} gate={gate}>
              <BudgetForm state={dialog} onClose={close} onDirtyChange={gate.setUnsaved} />
            </DetailPanel>
          ) : (
          <>
          <div className="flex items-center justify-between rounded-full bg-card p-1 ring-1 ring-line2">
            <Button variant="ghost" size="icon-sm" aria-label="Previous month" onClick={() => setMonth(addMonths(month, -1))}>
              <ChevronLeft />
            </Button>
            <span className="text-headline">{label}</span>
            <Button variant="ghost" size="icon-sm" aria-label="Next month" onClick={() => setMonth(addMonths(month, 1))}>
              <ChevronRight />
            </Button>
          </div>
          <section
            aria-label="This month"
            className="relative isolate overflow-hidden rounded-xl p-6 text-hero-ink ring-1 ring-white/8"
            style={{ background: "linear-gradient(160deg, var(--t-hero-from), var(--t-hero-to))" }}
          >
            <BudgetRing share={totals.limit ? totals.spent / totals.limit : 0} level={totals.level}>
              <div>
                <p className="tabular font-display text-title2">{formatMoney(Math.abs(totals.left), { whole: true })}</p>
                <p className="text-caption text-hero-ink2">{totals.left < 0 ? `Over ${thisMonth ? "this month" : "that month"}` : `Left ${thisMonth ? "this month" : "in " + monthName(m ?? 1)}`}</p>
              </div>
            </BudgetRing>
            <p className="mt-4 text-center text-footnote text-hero-ink2">
              {formatMoney(totals.spent, { whole: true })} spent of {formatMoney(totals.limit, { whole: true })}
            </p>
            {pace ? <p className="text-center text-footnote text-hero-ink">About {formatMoney(pace, { whole: true })} a day for {daysLeft} more {daysLeft === 1 ? "day" : "days"}</p> : null}
          </section>
          <section className="flex flex-col gap-2">
            <Link to="/recurring" className="group flex items-center gap-3 rounded-xl bg-card p-4 ring-1 ring-line2 outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40">
              <CalendarClock className="size-5 text-ink2" aria-hidden="true" />
              <span className="flex-1 text-body">Bills and recurring</span>
              <ChevronRight className="size-5 text-ink2" aria-hidden="true" />
            </Link>
            {[
              { icon: PiggyBank, title: "Goals", detail: "Coming soon" },
              { icon: HandCoins, title: "Lent and borrowed", detail: "Coming soon" },
            ].map((x) => (
              <div key={x.title} className="flex items-center gap-3 rounded-xl bg-card p-4 ring-1 ring-line2">
                <x.icon className="size-5 text-ink2" aria-hidden="true" />
                <span className="flex-1 text-body">{x.title}</span>
                <span className="rounded-full bg-card2 px-2.5 py-1 text-caption text-ink2">{x.detail}</span>
              </div>
            ))}
          </section>
          </>
          )}
        </div>

        <div className="flex flex-col gap-3">
          {query.isPending ? (
            <Skeleton className="h-64 rounded-xl" />
          ) : query.isError ? (
            <div className="flex flex-col items-start gap-3">
              <InlineMessage warn message="Your budgets didn't load. Check your connection and try again." />
              <Button variant="secondary" onClick={() => void query.refetch()}>
                Try again
              </Button>
            </div>
          ) : list.length === 0 ? (
            <EmptyState icon={Target} title={`No budgets for ${monthName(m ?? 1)}`} body="Set a limit for a category and see how much is left as you spend." action={<Button onClick={add}>Add a budget</Button>} />
          ) : (
            list.map((b) => <BudgetTile key={b.id} budget={b} name={categories.get(b.categoryId)?.name ?? "Category"} category={categories.get(b.categoryId)} onOpen={() => gate.ask(() => setDialog({ mode: "edit", budget: b }))} />)
          )}
        </div>
      </div>
      <DetailDialog open={!wide && !!dialog} title={heading?.title ?? ""} description={heading?.description} onClose={close} gate={gate}>
        {dialog ? <BudgetForm state={dialog} onClose={close} onDirtyChange={gate.setUnsaved} /> : null}
      </DetailDialog>
    </>
  );
}

function BudgetTile({ budget: b, name, category, onOpen }: { budget: Budget; name: string; category?: Parameters<typeof CategoryToken>[0]["category"]; onOpen: () => void }) {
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
