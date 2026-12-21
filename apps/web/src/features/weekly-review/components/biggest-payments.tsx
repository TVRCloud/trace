import type { Category } from "@trace/shared/categories";
import { shortDay } from "@trace/shared/dates";
import { signedAmount } from "@trace/shared/money-display";
import type { WeeklyReview } from "@trace/shared/weekly-review";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { ListRow } from "@/components/layout/list-row";
import { CategoryToken } from "@/components/brand/category-token";
import { transactionTitle } from "@/utils/transaction-title";

/** The week's biggest payments, titled like transaction rows: payee, else category name. */
export function BiggestPayments({ items, categories, today }: { items: WeeklyReview["biggest"]; categories: Map<string, Category>; today: string }) {
  if (!items.length) return null;
  return (
    <Card aria-labelledby="week-biggest">
      <CardHeader id="week-biggest" title="Biggest payments" />
      <ul className="-mx-3">
        {items.map((t) => {
          const category = categories.get(t.categoryId ?? "");
          return (
            <li key={t.id}>
              <ListRow
                leading={<CategoryToken category={category} className="size-10" />}
                title={transactionTitle({ payee: t.payee, type: "expense" }, category)}
                subtitle={shortDay(t.localDate, today, { weekday: true })}
                amount={{ text: signedAmount("expense", t.amount) }}
              />
            </li>
          );
        })}
      </ul>
    </Card>
  );
}
