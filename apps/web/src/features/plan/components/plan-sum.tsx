import { ChevronRight } from "lucide-react";
import type { Category } from "@trace/shared/categories";
import { formatWhole } from "@trace/shared/money";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { TextLink } from "@/components/ui/text-link";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import { sumLines } from "../utils/plan-page";

/** "How we got there": the figure as a sum, one line per part, ending with Left to spend. "More detail" opens the full breakdown. */
export function PlanSum({ plan, categories, onMore }: { plan: PlanMonth; categories: ReadonlyMap<string, Category>; onMore: () => void }) {
  const { mask } = useHideBalance();
  const lines = sumLines(plan, (id) => (id ? (categories.get(id)?.name ?? "A category") : "Bill"));
  return (
    <div className="flex min-w-0 flex-col items-stretch">
      <h3 id="plan-sum" className="text-footnote font-semibold text-hero-ink2">
        How we got there
      </h3>
      <dl aria-labelledby="plan-sum" className="flex flex-col">
        {lines.map((l) => {
          const total = l.key === "left";
          return (
            <div key={l.key} className={cn("flex items-baseline justify-between gap-3 py-2", total ? "pt-3" : "border-b border-hero-line")}>
              <dt className={cn("min-w-0 text-body-sm", total ? "font-semibold" : "text-hero-ink2")}>
                {l.label}
                {l.detail ? <span className="block text-footnote text-hero-ink2">{mask(l.detail)}</span> : null}
              </dt>
              <dd className={cn("tabular shrink-0 text-body-sm", total ? "text-headline" : "font-semibold")}>
                {l.minus ? (
                  <>
                    <span className="sr-only">minus </span>
                    <span aria-hidden="true">− </span>
                  </>
                ) : null}
                {mask(formatWhole(l.amount))}
              </dd>
            </div>
          );
        })}
      </dl>
      <TextLink onClick={onMore} tone="plan" className="mt-1 min-h-11 self-start">
        More detail
        <ChevronRight aria-hidden="true" />
      </TextLink>
    </div>
  );
}
