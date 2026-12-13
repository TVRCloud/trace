import { CreditCard } from "lucide-react";
import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { cn } from "@/lib/utils";
import { breakdownLines, cardDueLines } from "@trace/shared/plan-breakdown";
import { basisText } from "@trace/shared/plan-text";

/**
 * "How this is worked out": the figure as a sum, one line per part, ending with Left to spend under a rule. Each
 * line reads whole for a screen reader ("minus Bills still due, ₹4,320: Netflix 15 Dec…"). Card dues follow as
 * information, since card spends are counted when swiped.
 */
export function PlanBreakdown({ plan, categories }: { plan: PlanMonth; categories: ReadonlyMap<string, Category> }) {
  const name = (id: string | null) => (id ? (categories.get(id)?.name ?? "A category") : "Bill");
  const lines = breakdownLines(plan, name);
  const cards = cardDueLines(plan.cards);
  const basis = basisText(plan.income.basis);
  return (
    <div className="flex flex-col gap-4">
      {basis ? <p className="text-footnote text-ink2">{basis}.</p> : null}
      <dl className="flex flex-col">
        {lines.map((l) => {
          const total = l.key === "left";
          return (
            <div key={l.key} className={cn("grid grid-cols-[1.25rem_minmax(0,1fr)_auto] gap-x-2 py-2.5", total ? "mt-1 border-t-2 border-ink/80 pt-3" : "border-b border-line2")}>
              <span className="tabular text-body text-ink2" aria-hidden="true">
                {total ? "=" : l.minus ? "−" : ""}
              </span>
              <dt className={cn("min-w-0", total ? "text-headline" : "text-body-sm")}>
                <span className="sr-only">{total ? "equals " : l.minus ? "minus " : ""}</span>
                {l.label}
                {l.detail ? <span className="block text-footnote text-ink2">{l.detail}</span> : null}
              </dt>
              <dd className={cn("tabular text-right", total ? "font-display text-title3" : "text-body-sm")}>{formatMoney(l.amount, { whole: true })}</dd>
            </div>
          );
        })}
      </dl>
      {cards.length ? (
        <div className="flex items-start gap-3 rounded-md bg-card2 p-3.5 text-footnote">
          <CreditCard className="mt-0.5 size-4.5 shrink-0 text-ink2" aria-hidden="true" />
          <p>
            <span className="text-ink">Card bills due: {cards.join(", ")}.</span> <span className="text-ink2">Already counted when you spent it, so not taken away again.</span>
          </p>
        </div>
      ) : null}
    </div>
  );
}
