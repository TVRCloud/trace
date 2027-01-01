import { ChevronRight, Receipt } from "lucide-react";
import type { Category } from "@trace/shared/categories";
import { formatWhole } from "@trace/shared/money";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { ListRow } from "@/components/layout/list-row";
import { RowIcon } from "@/components/layout/row-icon";
import { TextLink } from "@/components/ui/text-link";
import { cn } from "@/lib/utils";
import { billWhen, monthOf } from "../utils/plan-page";

/** Bills shown on Plan; the rest are on Bills. */
const SHOWN = 5;
const TONE = { overdue: "text-expense", soon: "text-link", later: "" } as const;

/** This or a coming month's bills still due, soonest first, from the plan's own data (no request of its own). Past months have none, so the page leaves the card out. */
export function BillsCard({ plan, categories, today }: { plan: PlanMonth; categories: ReadonlyMap<string, Category>; today: string }) {
  const thisMonth = plan.month === today.slice(0, 7);
  const bills = plan.bills.items.slice(0, SHOWN);
  return (
    <Card aria-labelledby="plan-bills">
      <CardHeader
        id="plan-bills"
        title={thisMonth ? "Bills this month" : `Bills in ${monthOf(plan.month)}`}
        action={
          <TextLink to="/recurring" className="min-h-11">
            All bills
            <ChevronRight aria-hidden="true" />
          </TextLink>
        }
      />
      {bills.length ? (
        <ul className="-mx-3 flex flex-col">
          {bills.map((b) => {
            const when = billWhen(b.date, today);
            return (
              <li key={`${b.seriesId}-${b.date}`}>
                <ListRow
                  leading={<RowIcon icon={Receipt} tone={when.tone === "later" ? "neutral" : "ember"} />}
                  title={b.payee || (b.categoryId ? categories.get(b.categoryId)?.name : undefined) || "Bill"}
                  subtitle={<span className={cn("tabular", TONE[when.tone])}>{when.text}</span>}
                  amount={{ text: formatWhole(b.amount) }}
                />
              </li>
            );
          })}
        </ul>
      ) : (
        <div className="flex flex-col items-start">
          <p className="text-body-sm text-ink2">{thisMonth ? "No bills left this month." : `No bills left in ${monthOf(plan.month)}.`}</p>
          <TextLink to="/recurring" search={{ add: "bill" }} className="min-h-11">
            Add a bill
          </TextLink>
        </div>
      )}
    </Card>
  );
}
