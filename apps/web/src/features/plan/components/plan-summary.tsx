import { useQuery } from "@tanstack/react-query";
import type { Category } from "@trace/shared/categories";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { CalendarOff } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { useShell } from "@/components/layout/shell-context";
import { accountsQuery } from "@/lib/accounts";
import { cn } from "@/lib/utils";
import { useMonthEnd } from "../hooks/use-month-end";
import { monthOf, nothingRecorded } from "../utils/plan-page";
import { LeftToSpendHero } from "./left-to-spend-hero";
import { MonthEndCard } from "./month-end-card";
import { PlanHeroSkeleton } from "./plan-hero-skeleton";
import { PlanInvitation } from "./plan-invitation";

/**
 * Plan's top: the hero (or, when no figure can be made, the invitation; a past month with nothing in it says so), and
 * the month-end card in the first week of a month. The hero is drawn only from loaded data, never zeros while loading or
 * after a failure (the budgets' error covers that); a month being switched stays dimmed until the next.
 */
export function PlanSummary({
  plan,
  categories,
  label,
  dimmed,
  loading,
  today,
  thisMonth,
  onSetUp,
  onBreakdown,
}: {
  plan: PlanMonth | undefined;
  categories: ReadonlyMap<string, Category>;
  label: string;
  dimmed: boolean;
  loading: boolean;
  today: string;
  thisMonth: boolean;
  onSetUp: () => void;
  onBreakdown: () => void;
}) {
  const { openNewEntry } = useShell();
  const accounts = useQuery(accountsQuery).data ?? [];
  const monthEnd = useMonthEnd(today, thisMonth);
  const savingsAccount = accounts.find((a) => a.archivedAt === null && a.countsAsSavings === true);

  return (
    <>
      {plan ? (
        <div aria-busy={dimmed} className={cn("transition-opacity", dimmed && "opacity-60")}>
          {nothingRecorded(plan, today) ? (
            <EmptyState icon={CalendarOff} title={`Nothing recorded in ${monthOf(plan.month)} ${plan.month.slice(0, 4)}`} body="Trace counts from your first payment." />
          ) : plan.leftToSpend === null ? (
            <PlanInvitation onSetUp={onSetUp} />
          ) : (
            <LeftToSpendHero plan={plan} categories={categories} thisMonth={plan.month === today.slice(0, 7)} label={label} onBreakdown={onBreakdown} onSetUp={onSetUp} />
          )}
        </div>
      ) : loading ? (
        <PlanHeroSkeleton label="Loading this month" />
      ) : null}
      {monthEnd.month && monthEnd.left ? (
        <MonthEndCard
          month={monthEnd.month}
          left={monthEnd.left}
          onDismiss={monthEnd.dismiss}
          onRecord={() => openNewEntry({ type: "transfer", toAccountId: savingsAccount?.id, amount: monthEnd.left ?? undefined })}
        />
      ) : null}
    </>
  );
}
