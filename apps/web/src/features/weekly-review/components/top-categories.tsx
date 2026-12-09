import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { WeeklyReview } from "@trace/shared/weekly-review";
import { CategoryToken } from "@/components/brand/category-token";

/** Where the week's money went: each top category with its amount and a bar for its share of the total. */
export function TopCategories({ items, total, categories }: { items: WeeklyReview["topCategories"]; total: number; categories: Map<string, Category> }) {
  if (!items.length) return null;
  return (
    <section className="rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="week-categories">
      <h2 id="week-categories" className="text-headline">
        Top categories
      </h2>
      <ul className="mt-2 divide-y divide-line2">
        {items.map((c) => {
          const category = categories.get(c.categoryId ?? "");
          const share = total ? Math.round((c.spent / total) * 100) : 0;
          return (
            <li key={c.categoryId ?? "none"} className="flex items-center gap-3 py-2.5">
              <CategoryToken category={category} className="size-9" />
              <span className="min-w-0 flex-1">
                <span className="flex items-baseline justify-between gap-3">
                  <span className="truncate text-body-sm">{category?.name ?? "Other"}</span>
                  <span className="tabular text-body-sm">{formatMoney(c.spent, { whole: true })}</span>
                </span>
                <span className="mt-1.5 block h-1.5 overflow-hidden rounded-full bg-card2" aria-hidden="true">
                  <span className="block h-full rounded-full" style={{ width: `${share}%`, backgroundColor: `var(--t-row-${category?.color ?? "graphite"})` }} />
                </span>
                <span className="sr-only">{share}% of the week</span>
              </span>
            </li>
          );
        })}
      </ul>
    </section>
  );
}
