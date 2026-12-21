import { formatWhole } from "@trace/shared/money";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { FigureList } from "@/components/layout/figure-list";
import { useHideBalance } from "@/hooks/use-hide-balance";

/** The four figures under the hero: take-home, received, spent so far (needs, wants, not sorted) and bills still due. */
export function PlanFigures({ plan }: { plan: PlanMonth }) {
  const { mask } = useHideBalance();
  const items = [
    ...(plan.income.plan !== null ? [{ label: plan.income.basis === "set" ? "Take-home" : "Income, 3-month average", value: plan.income.plan }] : []),
    { label: "Received", value: plan.income.cameIn },
    { label: "Spent", value: plan.spent.needs + plan.spent.wants + plan.spent.unsorted },
    { label: "Bills still due", value: plan.bills.total },
  ];
  return (
    <FigureList items={items.map((i) => ({ label: i.label, value: mask(formatWhole(i.value)) }))} onHero className="border-t border-hero-line pt-4" />
  );
}
