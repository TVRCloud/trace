import { keepPreviousData, useQuery } from "@tanstack/react-query";
import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import { LineChart } from "lucide-react";
import { useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { QueryState } from "@/components/feedback/query-state";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { PageHeader } from "@/components/layout/page-header";
import { Segmented } from "@/components/ui/segmented";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { categoriesQuery } from "@/lib/categories";
import { cn } from "@/lib/utils";
import { type Trends, type TrendsMonths, trendsQuery } from "../api/trends-api";
import { historyState, periodRange, shortMonth, spentTotal, startDayNote, summaryLine, usualPeriods } from "../utils/trends-text";
import { CategoryTable } from "./category-table";
import { TopPayees } from "./top-payees";
import { TrendBars } from "./trend-bars";
import { TrendsSkeleton } from "./trends-skeleton";

const money = (paise: number) => formatMoney(paise, { whole: true });

const RANGES: TrendsMonths[] = [6, 12];

const RANGE_OPTIONS = RANGES.map((n) => ({ value: String(n), label: `${n} months` }));

/** The 6 / 12 months switch. */
function RangeToggle({ value, onChange }: { value: TrendsMonths; onChange: (months: TrendsMonths) => void }) {
  return <Segmented label="Months to show" value={String(value)} options={RANGE_OPTIONS} onChange={(v) => onChange(v === "12" ? 12 : 6)} />;
}

function TrendsBody({ data, dimmed, onSelect, categories }: { data: Trends; dimmed: boolean; onSelect: (key: string) => void; categories: ReadonlyMap<string, Category> }) {
  const { mask } = useHideBalance();
  const plain = data.basis === "plain";
  const selected = data.periods.find((p) => p.key === data.selected) ?? data.periods.at(-1);
  const history = historyState(data);
  const usual = usualPeriods(data);
  if (!selected) return null;
  const monthLabel = `${shortMonth(selected.key)} ${selected.key.slice(0, 4)}${selected.current ? `, so far${selected.daysLeft === undefined ? "" : ` (${selected.daysLeft} ${selected.daysLeft === 1 ? "day" : "days"} left)`}` : ""}`;
  const note = startDayNote(data.monthStartsOn);
  const stats = [
    ...(selected.income > 0 ? [{ label: "Came in", value: money(selected.income) }] : []),
    { label: "Spent", value: money(spentTotal(selected)) },
    { label: selected.saved < 0 ? "Taken from savings" : selected.savingsRate === null ? "Saved" : `Saved (${selected.savingsRate}%)`, value: money(Math.abs(selected.saved)) },
  ];
  return (
    <div className="flex flex-col gap-4.5">
      <div className="grid grid-cols-1 items-stretch gap-4.5 lg:grid-cols-12">
        <Card aria-label="Months at a glance" className="lg:col-span-8">
          <CardHeader title="Spending by month" meta={periodRange(selected)} />
          <dl aria-hidden="true" className="tabular flex flex-wrap gap-x-6 gap-y-1">
            {stats.map((s) => (
              <div key={s.label}>
                <dt className="text-footnote text-ink2">{s.label}</dt>
                <dd className="font-display text-title3">{mask(s.value)}</dd>
              </div>
            ))}
          </dl>
          <p className="sr-only">{mask(summaryLine(selected))}</p>
          <TrendBars periods={data.periods} plain={plain} selected={selected.key} onSelect={onSelect} />
          {selected.current ? <p className="text-footnote text-ink2">This month is still running, so its figures are partial.</p> : null}
          {history === "one" ? <p className="text-footnote text-ink2">Next month you'll see how it compares.</p> : null}
          {note ? <p className="text-footnote text-ink2">{note}</p> : null}
        </Card>
        <div aria-busy={dimmed} className={cn("flex min-w-0 flex-col transition-opacity lg:col-span-4", dimmed && "opacity-60")}>
          <TopPayees payees={data.payees} heading={monthLabel} />
        </div>
      </div>
      <div aria-busy={dimmed} className={cn("transition-opacity", dimmed && "opacity-60")}>
        <CategoryTable rows={data.categories} categories={categories} usual={usual} heading={monthLabel} />
      </div>
    </div>
  );
}

function useCategoryMap() {
  const query = useQuery(categoriesQuery);
  return new Map((query.data ?? []).map((c) => [c.id, c]));
}

/**
 * Trends (wave 3a, under Plan): the last 6 or 12 months as one stacked bar chart, then the selected month's categories
 * against their usual and its top payees. Tapping a bar moves the table and payees to that month; the last answer stays
 * on screen, dimmed, while the next one loads.
 */
export function TrendsPage() {
  const [months, setMonths] = useState<TrendsMonths>(6);
  const [period, setPeriod] = useState<string | undefined>();
  const query = useQuery({ ...trendsQuery(months, period), placeholderData: keepPreviousData });
  const categories = useCategoryMap();
  const note = query.data ? startDayNote(query.data.monthStartsOn) : null;

  return (
    <>
      <PageHeader
        title="Trends"
        subtitle={note ?? "How your months compare."}
        back={{ to: "/plan", label: "Back to Plan" }}
        actions={
          <RangeToggle
            value={months}
            onChange={(n) => {
              setMonths(n);
              setPeriod(undefined);
            }}
          />
        }
      />
      <QueryState
        query={query}
        what="load your trends"
        skeleton={<TrendsSkeleton />}
        isEmpty={(d) => historyState(d) === "empty"}
        empty={<EmptyState icon={LineChart} title="Trends fill in after your first month." body="Once you've added some spending, each month shows up here as a bar, so you can see how they compare." />}
      >
        {(data) => <TrendsBody data={data} dimmed={query.isPlaceholderData} categories={categories} onSelect={(key) => setPeriod(key === data.periods.at(-1)?.key ? undefined : key)} />}
      </QueryState>
    </>
  );
}
