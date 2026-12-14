import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { WeeklyReview } from "@trace/shared/weekly-review";
import { CategoryToken } from "@/components/brand/category-token";
import { CardHeader } from "@/components/layout/card-header";
import { Meter } from "@/components/ui/meter";
import { useHideBalance } from "@/hooks/use-hide-balance";

/** Where the week's money went, drawn on the hero: each top category with its amount and a bar for its share of the total. */
export function TopCategories({ items, total, categories }: { items: WeeklyReview["topCategories"]; total: number; categories: Map<string, Category> }) {
  const { mask } = useHideBalance();
  if (!items.length) return null;
  return (
    <section aria-labelledby="week-categories" className="flex min-w-0 flex-col gap-3">
      <CardHeader id="week-categories" title="Top categories" />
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
                <Meter label={`${category?.name ?? "Other"} share of the week`} value={share} max={100} size="sm" onHero color={`var(--t-row-${category?.color ?? "graphite"})`} valueText={`${share}% of the week`} className="mt-1.5" />
              </span>
            </li>
          );
        })}
      </ul>
    </section>
  );
}
