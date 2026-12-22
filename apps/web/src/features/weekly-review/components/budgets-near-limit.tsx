import type { Category } from "@trace/shared/categories";
import { formatShown, formatWhole, shownLeft } from "@trace/shared/money";
import type { WeeklyReview } from "@trace/shared/weekly-review";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { ListRow } from "@/components/layout/list-row";
import { CategoryToken } from "@/components/brand/category-token";
import { TextLink } from "@/components/ui/text-link";
import { useHideBalance } from "@/hooks/use-hide-balance";

/** This month's budgets at or past their warning level, linking to Plan. Hidden when there are none. */
export function BudgetsNearLimit({ items, categories }: { items: WeeklyReview["budgetsNearLimit"]; categories: Map<string, Category> }) {
  const { mask } = useHideBalance();
  if (!items.length) return null;
  return (
    <Card aria-labelledby="week-budgets">
      <CardHeader id="week-budgets" title="Budgets close to the limit" action={<TextLink to="/plan">Open plan</TextLink>} />
      <ul className="-mx-3">
        {items.map((b) => {
          const category = categories.get(b.categoryId);
          return (
            <li key={b.categoryId}>
              <ListRow
                leading={<CategoryToken category={category} className="size-10" />}
                title={category?.name ?? "Other"}
                subtitle={<span className="tabular">{mask(`${formatWhole(b.spent)} of ${formatWhole(b.limit)}`)}</span>}
                amount={{ text: b.over ? `${formatShown(-shownLeft(b.limit, b.spent))} over` : `${formatShown(shownLeft(b.limit, b.spent))} left`, tone: b.over ? "expense" : "muted" }}
              />
            </li>
          );
        })}
      </ul>
    </Card>
  );
}
