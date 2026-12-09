import { Link } from "@tanstack/react-router";
import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { WeeklyReview } from "@trace/shared/weekly-review";
import { CategoryToken } from "@/components/brand/category-token";
import { cn } from "@/lib/utils";

/** This month's budgets at or past their warning level, linking to Plan. Hidden when there are none. */
export function BudgetsNearLimit({ items, categories }: { items: WeeklyReview["budgetsNearLimit"]; categories: Map<string, Category> }) {
  if (!items.length) return null;
  return (
    <section className="rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="week-budgets">
      <div className="flex items-baseline justify-between">
        <h2 id="week-budgets" className="text-headline">
          Budgets close to the limit
        </h2>
        <Link to="/plan" className="text-subhead text-link hover:underline">
          Open Plan
        </Link>
      </div>
      <ul className="mt-2 divide-y divide-line2">
        {items.map((b) => {
          const category = categories.get(b.categoryId);
          return (
            <li key={b.categoryId} className="flex items-center gap-3 py-2.5">
              <CategoryToken category={category} className="size-9" />
              <span className="min-w-0 flex-1">
                <span className="block truncate text-body-sm">{category?.name ?? "Other"}</span>
                <span className="tabular block text-caption text-ink2">
                  {formatMoney(b.spent, { whole: true })} of {formatMoney(b.limit, { whole: true })}
                </span>
              </span>
              <span className={cn("text-footnote", b.over ? "text-expense" : "text-ink2")}>
                {b.over ? `${formatMoney(b.spent - b.limit, { whole: true })} over` : `${formatMoney(b.limit - b.spent, { whole: true })} left`}
              </span>
            </li>
          );
        })}
      </ul>
    </section>
  );
}
