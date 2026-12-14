import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { WeeklyReview } from "@trace/shared/weekly-review";
import { CategoryToken } from "@/components/brand/category-token";
import { useHideBalance } from "@/hooks/use-hide-balance";

/** Where the week's money went, drawn on the hero: each top category with its amount and a bar for its share of the total. */
export function TopCategories({ items, total, categories }: { items: WeeklyReview["topCategories"]; total: number; categories: Map<string, Category> }) {
  const { mask } = useHideBalance();
  if (!items.length) return null;
  return (
    <section aria-labelledby="week-categories" className="flex min-w-0 flex-col gap-3">
      <h2 id="week-categories" className="text-headline">
        Top categories
      </h2>
      <ul className="flex flex-col gap-3">
        {items.map((c) => {
          const category = categories.get(c.categoryId ?? "");
          const share = total ? Math.round((c.spent / total) * 100) : 0;
          return (
            <li key={c.categoryId ?? "none"} className="flex items-center gap-3">
              <CategoryToken category={category} className="size-9" />
              <span className="min-w-0 flex-1">
                <span className="flex items-baseline justify-between gap-3">
                  <span className="truncate text-subhead">{category?.name ?? "Other"}</span>
                  <span className="tabular text-subhead">{mask(formatMoney(c.spent, { whole: true }))}</span>
                </span>
                <span className="mt-1.5 block h-1.5 overflow-hidden rounded-full bg-hero-line" aria-hidden="true">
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
