import { Link } from "@tanstack/react-router";
import { ChevronRight, Info } from "lucide-react";
import { formatMoney } from "@trace/shared/money";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { Button } from "@/components/ui/button";
import { BUCKET_COLORS } from "@trace/shared/plan-buckets";
import { splitLabel } from "@trace/shared/plan-split";
import { overTargetText, savingsText, wantsPaceText } from "@trace/shared/plan-text";
import { SplitBarRow } from "./split-bar-row";

type Split = NonNullable<PlanMonth["split"]>;

/**
 * Needs, wants, savings (ADR 0036): three bars against the split's targets, a pace mark on wants only (needs are
 * lumpy, savings show progress), money not sorted as its own line, and one calm line on pace and savings. Budgets
 * above a bucket's target get a soft line; nothing is blocked and nothing is red. `running` is the current month.
 */
export function SplitCard({ split, unsorted, running, onChange }: { split: Split; unsorted: number; running: boolean; onChange: () => void }) {
  const notes = [overTargetText("needs", split.needs.inBudgets, split.needs.target, split.percent.needs), overTargetText("wants", split.wants.inBudgets, split.wants.target, split.percent.wants)].filter(
    (x): x is string => x !== null,
  );
  return (
    <section className="flex flex-col gap-4 rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="plan-split">
      <div className="flex items-center gap-3">
        <h2 id="plan-split" className="flex-1 text-headline">
          Needs, wants, savings
        </h2>
        <span className="tabular rounded-full bg-card2 px-2.5 py-1 text-caption text-ink2">{splitLabel(split.percent)}</span>
        <Button variant="ghost" size="sm" onClick={onChange} aria-label="Change split">
          Change
        </Button>
      </div>
      <SplitBarRow label="Needs" value={split.needs.spent} target={split.needs.target} color={BUCKET_COLORS.need} />
      <SplitBarRow label="Wants" value={split.wants.spent} target={split.wants.target} color={BUCKET_COLORS.want} pace={running ? split.wants.paceSpent : undefined} />
      <SplitBarRow label="Saved" value={split.savings.saved} target={split.savings.target} color={BUCKET_COLORS.savings} />
      {unsorted > 0 ? (
        <p className="flex flex-wrap items-center gap-x-2 text-footnote text-ink2">
          <span className="size-2 rounded-full" style={{ backgroundColor: BUCKET_COLORS.unsorted }} aria-hidden="true" />
          <span className="tabular">Not sorted {formatMoney(unsorted, { whole: true })}</span>
          <Link to="/categories" className="flex items-center rounded-sm text-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
            Sort these
            <ChevronRight className="size-4" aria-hidden="true" />
          </Link>
        </p>
      ) : null}
      <p className="text-body-sm text-ink">
        {running ? `${wantsPaceText(split.wants)} ` : ""}
        {savingsText(split.savings)}
      </p>
      {notes.map((n) => (
        <p key={n} className="flex items-start gap-2 rounded-md bg-card2 p-3 text-footnote text-ink">
          <Info className="mt-0.5 size-4 shrink-0 text-ink2" aria-hidden="true" />
          <span>
            {n} <span className="text-ink2">Change the split or a budget if this month needs it.</span>
          </span>
        </p>
      ))}
    </section>
  );
}
