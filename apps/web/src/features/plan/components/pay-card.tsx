import { ChevronRight, Info } from "lucide-react";
import { formatWhole } from "@trace/shared/money";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { BUCKET_COLORS } from "@trace/shared/plan-buckets";
import { overTargetText, savingsText, wantsPaceText } from "@trace/shared/plan-text";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { Button } from "@/components/ui/button";
import { TextLink } from "@/components/ui/text-link";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { SplitBarRow } from "./split-bar-row";

/**
 * "Where your pay goes": needs, wants and savings against their targets (a pace mark on wants, money not sorted, the
 * plan's own sentences). With the split off it offers it. Only drawn when there is a plan.
 */
export function PayCard({ plan, thisMonth, onSetUp }: { plan: PlanMonth; thisMonth: boolean; onSetUp: () => void }) {
  const { mask } = useHideBalance();
  const split = plan.split;
  const offerSplit = plan.income.basis === "set" || plan.income.basis === "average";
  const notes = split
    ? [overTargetText("needs", split.needs.inBudgets, split.needs.target, split.percent.needs), overTargetText("wants", split.wants.inBudgets, split.wants.target, split.percent.wants)].filter((x): x is string => x !== null)
    : [];
  return (
    <Card aria-labelledby="plan-pay">
      <CardHeader
        id="plan-pay"
        title="Where your pay goes"
        action={
          split ? (
            <TextLink onClick={onSetUp} className="min-h-11">
              Change
              <ChevronRight aria-hidden="true" />
            </TextLink>
          ) : undefined
        }
      />
      {split ? (
        <>
          <SplitBarRow label="Needs" hint="rent, groceries, bills" value={split.needs.spent} target={split.needs.target} color={BUCKET_COLORS.need} />
          <SplitBarRow label="Wants" hint="eating out, shopping, fun" value={split.wants.spent} target={split.wants.target} color={BUCKET_COLORS.want} pace={thisMonth ? split.wants.paceSpent : undefined} />
          <SplitBarRow label="Savings" hint="money you put aside" value={split.savings.saved} target={split.savings.target} color={BUCKET_COLORS.savings} />
          {plan.spent.unsorted > 0 ? (
            <p className="flex flex-wrap items-center gap-x-2 text-footnote text-ink2">
              <span className="size-2 rounded-full" style={{ backgroundColor: BUCKET_COLORS.unsorted }} aria-hidden="true" />
              <span className="tabular">Not sorted {mask(formatWhole(plan.spent.unsorted))}</span>
              <TextLink to="/categories" size="footnote" className="min-h-11">
                Sort these
                <ChevronRight aria-hidden="true" />
              </TextLink>
            </p>
          ) : null}
          <p className="tabular text-body-sm">{mask(`${thisMonth ? `${wantsPaceText(split.wants)} ` : ""}${savingsText(split.savings)}`)}</p>
          {notes.map((n) => (
            <p key={n} className="tabular flex items-start gap-2 text-footnote text-ink2">
              <Info className="mt-0.5 size-4 shrink-0" aria-hidden="true" />
              <span>{mask(n)} Change the split or a budget if this month needs it.</span>
            </p>
          ))}
        </>
      ) : (
        <div className="flex flex-col items-start gap-2">
          <h3 className="text-headline">{offerSplit ? "Split your pay into needs, wants and savings" : "Add your take-home pay"}</h3>
          <p className="max-w-[44ch] text-body-sm text-ink2">
            {offerSplit ? "See each part against what you've spent, and how much of this month's savings is still to go." : "Then Trace can set aside savings and show each part of your pay against what you've spent."}
          </p>
          <Button variant="secondary" onClick={onSetUp}>
            {offerSplit ? "Set up the split" : "Plan your month"}
          </Button>
        </div>
      )}
    </Card>
  );
}
