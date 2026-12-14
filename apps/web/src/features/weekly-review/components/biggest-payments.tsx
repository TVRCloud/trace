import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import { dayLabel } from "@trace/shared/transactions";
import type { WeeklyReview } from "@trace/shared/weekly-review";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { CategoryToken } from "@/components/brand/category-token";
import { useHideBalance } from "@/hooks/use-hide-balance";

/** The week's biggest payments, titled like transaction rows: payee, else category name. */
export function BiggestPayments({ items, categories, today }: { items: WeeklyReview["biggest"]; categories: Map<string, Category>; today: string }) {
  const { mask } = useHideBalance();
  if (!items.length) return null;
  return (
    <Card aria-labelledby="week-biggest">
      <CardHeader id="week-biggest" title="Biggest payments" />
      <ul className="divide-y divide-line2">
        {items.map((t) => {
          const category = categories.get(t.categoryId ?? "");
          return (
            <li key={t.id} className="flex items-center gap-3 py-2.5">
              <CategoryToken category={category} className="size-9" />
              <span className="min-w-0 flex-1">
                <span className="block truncate text-subhead">{t.payee || (category?.name ?? "Other")}</span>
                <span className="block text-caption text-ink2">{dayLabel(t.localDate, today)}</span>
              </span>
              <span className="tabular text-subhead">{mask(`−${formatMoney(t.amount)}`)}</span>
            </li>
          );
        })}
      </ul>
    </Card>
  );
}
