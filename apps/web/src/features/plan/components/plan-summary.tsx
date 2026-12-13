import { useQuery } from "@tanstack/react-query";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { SkeletonHero } from "@/components/feedback/skeleton-hero";
import { useShell } from "@/components/layout/shell-context";
import { accountsQuery } from "@/lib/accounts";
import { cn } from "@/lib/utils";
import { useMonthEnd } from "../hooks/use-month-end";
import { LeftToSpendHero } from "./left-to-spend-hero";
import { MonthEndCard } from "./month-end-card";
import { PlanInvitation } from "./plan-invitation";
import { PlanLinks } from "./plan-links";

/**
 * Plan's left column: the Left to spend hero (or the invitation when no figure can be made), the month-end card in
 * the first week of a month, and the other plans. The hero is drawn only from loaded data, never zeros while
 * loading or after a failure (the page's error covers that); a month being switched stays dimmed until the next.
 */
export function PlanSummary({
  plan,
  dimmed,
  loading,
  today,
  thisMonth,
  onSetUp,
  onBreakdown,
}: {
  plan: PlanMonth | undefined;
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
        <div className={cn("transition-opacity", dimmed && "opacity-60")}>
          {plan.leftToSpend === null ? <PlanInvitation onSetUp={onSetUp} /> : <LeftToSpendHero plan={plan} thisMonth={thisMonth} onBreakdown={onBreakdown} />}
        </div>
      ) : loading ? (
        <SkeletonHero tone="plan" label="Loading this month" />
      ) : null}
      {monthEnd.month && monthEnd.left ? (
        <MonthEndCard
          month={monthEnd.month}
          left={monthEnd.left}
          onDismiss={monthEnd.dismiss}
          onRecord={() => openNewEntry({ type: "transfer", toAccountId: savingsAccount?.id, amount: monthEnd.left ?? undefined })}
        />
      ) : null}
      <PlanLinks />
    </>
  );
}
