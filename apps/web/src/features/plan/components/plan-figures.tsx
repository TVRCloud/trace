import { formatMoney } from "@trace/shared/money";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { useHideBalance } from "@/hooks/use-hide-balance";

const money = (p: number) => formatMoney(p, { whole: true });

/** The four figures under the hero: take-home, came in, spent so far (needs, wants, not sorted) and bills still due. */
export function PlanFigures({ plan }: { plan: PlanMonth }) {
  const { mask } = useHideBalance();
  const items = [
    ...(plan.income.plan !== null ? [{ label: plan.income.basis === "set" ? "Take-home" : "Income, 3-month average", value: plan.income.plan }] : []),
    { label: "Came in", value: plan.income.cameIn },
    { label: "Spent", value: plan.spent.needs + plan.spent.wants + plan.spent.unsorted },
    { label: "Bills still due", value: plan.bills.total },
  ];
  return (
    <dl className="tabular grid grid-cols-[repeat(auto-fit,minmax(min(100%,8rem),1fr))] gap-x-5 gap-y-3 border-t border-hero-line pt-4">
      {items.map((i) => (
        <div key={i.label} className="min-w-0">
          <dt className="text-footnote text-hero-ink2">{i.label}</dt>
          <dd className="font-display text-title3">{mask(money(i.value))}</dd>
        </div>
      ))}
    </dl>
  );
}
