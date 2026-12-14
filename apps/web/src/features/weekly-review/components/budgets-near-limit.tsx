import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { WeeklyReview } from "@trace/shared/weekly-review";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { CategoryToken } from "@/components/brand/category-token";
import { TextLink } from "@/components/ui/text-link";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";

const money = (p: number) => formatMoney(p, { whole: true });

/** This month's budgets at or past their warning level, linking to Plan. Hidden when there are none. */
export function BudgetsNearLimit({ items, categories }: { items: WeeklyReview["budgetsNearLimit"]; categories: Map<string, Category> }) {
  const { mask } = useHideBalance();
  if (!items.length) return null;
  return (
    <Card aria-labelledby="week-budgets">
      <CardHeader id="week-budgets" title="Budgets close to the limit" action={<TextLink to="/plan">Open plan</TextLink>} />
      <ul className="divide-y divide-line2">
        {items.map((b) => {
          const category = categories.get(b.categoryId);
          return (
            <li key={b.categoryId} className="flex items-center gap-3 py-2.5">
              <CategoryToken category={category} className="size-9" />
              <span className="min-w-0 flex-1">
                <span className="block truncate text-subhead">{category?.name ?? "Other"}</span>
                <span className="tabular block text-caption text-ink2">{mask(`${money(b.spent)} of ${money(b.limit)}`)}</span>
              </span>
              <span className={cn("tabular text-footnote", b.over ? "text-expense" : "text-ink2")}>{mask(b.over ? `${money(b.spent - b.limit)} over` : `${money(b.limit - b.spent)} left`)}</span>
            </li>
          );
        })}
      </ul>
    </Card>
  );
}
