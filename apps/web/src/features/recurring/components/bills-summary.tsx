import { formatWhole } from "@trace/shared/money";
import { Card } from "@/components/layout/card";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import { type BillGroup, monthlyTotals } from "../utils/bill-groups";

const bills = (n: number) => (n === 1 ? "1 bill" : `${n} bills`);

type Tile = { id: string; label: string; value: string; note: string; alert?: boolean; income?: boolean };

/**
 * The top of Bills, a strip of equal tiles: what is overdue, due in the next 7 days and later this month (each with
 * how many), then what repeating spends, and income if any, come to in a month. Overdue is said in words, not only colour.
 */
export function BillsSummary({ groups }: { groups: BillGroup[] }) {
  const { mask } = useHideBalance();
  const find = (id: BillGroup["id"]) => groups.find((g) => g.id === id);
  const overdue = find("overdue");
  const week = find("week");
  const month = find("month");
  const monthly = monthlyTotals(groups);
  const tiles: Tile[] = [
    ...(overdue ? [{ id: "overdue", label: "Overdue", value: formatWhole(overdue.total), note: `${bills(overdue.items.length)} past due`, alert: true }] : []),
    { id: "week", label: "Next 7 days", value: formatWhole(week?.total ?? 0), note: week ? bills(week.items.length) : "No bills due" },
    { id: "month", label: "Rest of this month", value: formatWhole(month?.total ?? 0), note: month ? bills(month.items.length) : "No bills due" },
    { id: "spends", label: "Repeating spends a month", value: formatWhole(monthly.spends), note: "Added up over a month" },
    ...(monthly.income > 0 ? [{ id: "income", label: "Repeating income a month", value: formatWhole(monthly.income), note: "Added up over a month", income: true }] : []),
  ];
  return (
    <section aria-label="Bills at a glance" className="grid grid-cols-2 gap-3 sm:grid-cols-[repeat(auto-fit,minmax(min(100%,12rem),1fr))] sm:gap-4.5">
      {tiles.map((t) => (
        <Card as="div" padding="none" key={t.id} className="flex flex-col gap-0.5 p-3.5 sm:p-5">
          <p className="text-footnote text-ink2">{t.label}</p>
          <p className={cn("tabular font-display text-title3 sm:text-title2", t.alert && "text-expense", t.income && "text-income")}>{mask(t.value)}</p>
          <p className="text-footnote text-ink2">{t.note}</p>
        </Card>
      ))}
    </section>
  );
}
