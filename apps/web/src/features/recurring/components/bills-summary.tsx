import { formatWhole } from "@trace/shared/money";
import { StatStrip } from "@/components/layout/stat-strip";
import { StatTile } from "@/components/layout/stat-tile";
import { useHideBalance } from "@/hooks/use-hide-balance";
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
    <StatStrip phoneCols={2} aria-label="Bills at a glance">
      {tiles.map((t) => (
        <StatTile key={t.id} density="compact" label={t.label} value={mask(t.value)} note={t.note} tone={t.alert ? "expense" : t.income ? "income" : "ink"} />
      ))}
    </StatStrip>
  );
}
