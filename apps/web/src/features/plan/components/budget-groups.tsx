import type { Budget } from "@trace/shared/budgets";
import type { Category } from "@trace/shared/categories";
import { formatWhole } from "@trace/shared/money";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import type { Bucket } from "@trace/shared/money-plan-schemas";
import { BUCKET_COLORS, BUCKET_GROUP_LABELS, budgetsByBucket } from "@trace/shared/plan-buckets";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { BudgetList } from "./budget-list";

/** A group's subtitle: what the bucket spent, and how its budgets sit against its target. */
function groupLine(bucket: Bucket | null, plan: PlanMonth): string | null {
  const split = plan.split;
  if (!split || bucket === null) return null;
  if (bucket === "savings") return `${formatWhole(split.savings.saved)} saved`;
  const line = bucket === "need" ? split.needs : split.wants;
  const free = line.target - line.inBudgets;
  return `${formatWhole(line.spent)} spent · ${free >= 0 ? `${formatWhole(free)} not in a budget` : `budgets ${formatWhole(line.inBudgets)}`}`;
}

/**
 * With the split on, budgets sit inside their bucket (ADR 0036): one group per bucket, with what the bucket spent and
 * how much of its target isn't in a budget; not sorted last. Inside a group the budgets keep the list's order (near the limit first).
 */
export function BudgetGroups({
  budgets,
  plan,
  categories,
  pendingIds,
  selectedId,
  onOpen,
}: {
  budgets: readonly Budget[];
  plan: PlanMonth;
  categories: ReadonlyMap<string, Category>;
  pendingIds: ReadonlySet<string>;
  selectedId?: string;
  onOpen: (budget: Budget) => void;
}) {
  const { mask } = useHideBalance();
  return (
    <div className="flex flex-col gap-5">
      {budgetsByBucket(budgets, categories).map((g) => {
        const id = `budgets-${g.bucket ?? "unsorted"}`;
        const line = groupLine(g.bucket, plan);
        return (
          <section key={id} aria-labelledby={id} className="flex flex-col gap-1">
            <div className="flex flex-wrap items-baseline gap-x-2 px-3">
              <span className="size-2.5 shrink-0 self-center rounded-full" style={{ backgroundColor: BUCKET_COLORS[g.bucket ?? "unsorted"] }} aria-hidden="true" />
              <h3 id={id} className="text-headline">
                {g.bucket ? BUCKET_GROUP_LABELS[g.bucket] : "Not sorted"}
              </h3>
              {line ? <p className="tabular text-footnote text-ink2">{mask(line)}</p> : null}
            </div>
            <BudgetList budgets={g.budgets} categories={categories} pendingIds={pendingIds} selectedId={selectedId} onOpen={onOpen} />
          </section>
        );
      })}
    </div>
  );
}
