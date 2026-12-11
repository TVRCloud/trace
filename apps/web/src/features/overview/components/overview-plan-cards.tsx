import { ChevronRight } from "lucide-react";
import { Suspense, lazy, useState } from "react";
import { formatMoney } from "@trace/shared/money";
import type { SpendLimits } from "@trace/shared/overview";
import type { PlanSummary } from "@trace/shared/money-plan-schemas";
import { LeftToSpendCard } from "./left-to-spend-card";
import { SpendLimitCard } from "./spend-limit-card";

// Not visible at first paint: load on first use (design.md 7).
const PlanBreakdownDialog = lazy(() => import("@/components/money-plan/plan-breakdown-dialog").then((m) => ({ default: m.PlanBreakdownDialog })));
const PlanSetupDialog = lazy(() => import("@/components/money-plan/plan-setup-dialog").then((m) => ({ default: m.PlanSetupDialog })));

/**
 * The plan's place on Overview (ADR 0036): the Left to spend card replaces the daily limit card when a plan exists;
 * a daily limit set in Settings still wins, and its card says so. A weekly limit keeps its own card. No plan: the
 * limits card as before.
 */
export function OverviewPlanCards({ plan, limits, month }: { plan: PlanSummary | null; limits: SpendLimits; month: string }) {
  const [open, setOpen] = useState<"breakdown" | "setup" | null>(null);
  const openBreakdown = () => setOpen("breakdown");
  let cards;
  if (!plan) cards = <SpendLimitCard limits={limits} />;
  else if (plan.usesDailyLimit && limits.daily) {
    cards = (
      <SpendLimitCard
        limits={limits}
        note={
          <button type="button" onClick={openBreakdown} className="-mx-2 flex items-center gap-2 rounded-md px-2 py-1.5 text-left text-footnote text-ink2 outline-none hover:bg-card2 hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40">
            <span className="flex-1">
              Your daily limit is used here instead of your plan. <span className="tabular text-ink">{plan.overBy ? `${formatMoney(plan.overBy, { whole: true })} more than planned` : `${formatMoney(plan.leftToSpend, { whole: true })} left to spend`}</span> this month.
            </span>
            <ChevronRight className="size-4" aria-hidden="true" />
          </button>
        }
      />
    );
  } else {
    cards = (
      <>
        <LeftToSpendCard plan={plan} onOpen={openBreakdown} />
        <SpendLimitCard limits={{ daily: null, weekly: limits.weekly }} />
      </>
    );
  }
  return (
    <>
      {cards}
      {open ? (
        <Suspense fallback={null}>
          <PlanBreakdownDialog open={open === "breakdown"} month={month} onClose={() => setOpen(null)} onEdit={() => setOpen("setup")} />
          <PlanSetupDialog open={open === "setup"} onClose={() => setOpen(null)} />
        </Suspense>
      ) : null}
    </>
  );
}
