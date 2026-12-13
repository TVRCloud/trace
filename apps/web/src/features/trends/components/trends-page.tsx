import { keepPreviousData, useQuery } from "@tanstack/react-query";
import type { Category } from "@trace/shared/categories";
import { Link } from "@tanstack/react-router";
import { ChevronLeft, LineChart } from "lucide-react";
import { useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { QueryState } from "@/components/feedback/query-state";
import { PageHeader } from "@/components/layout/page-header";
import { categoriesQuery } from "@/lib/categories";
import { cn } from "@/lib/utils";
import { type Trends, type TrendsMonths, trendsQuery } from "../api/trends-api";
import { historyState, shortMonth, startDayNote, summaryLine, usualPeriods } from "../utils/trends-text";
import { CategoryTable } from "./category-table";
import { TopPayees } from "./top-payees";
import { TrendBars } from "./trend-bars";
import { TrendsSkeleton } from "./trends-skeleton";

const RANGES: TrendsMonths[] = [6, 12];

/** The 6 / 12 months switch: two buttons, the pressed one filled. */
function RangeToggle({ value, onChange }: { value: TrendsMonths; onChange: (months: TrendsMonths) => void }) {
  return (
    <div role="group" aria-label="Months to show" className="flex rounded-full bg-card p-1 ring-1 ring-line2">
      {RANGES.map((n) => (
        <button
          key={n}
          type="button"
          aria-pressed={value === n}
          onClick={() => onChange(n)}
          className={cn("rounded-full px-3.5 py-1.5 text-body-sm outline-none transition-colors focus-visible:ring-3 focus-visible:ring-ring/40", value === n ? "bg-card2 text-ink" : "text-ink2 hover:text-ink")}
        >
          {n} months
        </button>
      ))}
    </div>
  );
}

function TrendsBody({ data, dimmed, onSelect, categories }: { data: Trends; dimmed: boolean; onSelect: (key: string) => void; categories: ReadonlyMap<string, Category> }) {
  const plain = data.basis === "plain";
  const selected = data.periods.find((p) => p.key === data.selected) ?? data.periods.at(-1);
  const history = historyState(data);
  const usual = usualPeriods(data);
  if (!selected) return null;
  const monthLabel = `${shortMonth(selected.key)} ${selected.key.slice(0, 4)}${selected.current ? `, so far${selected.daysLeft === undefined ? "" : ` (${selected.daysLeft} ${selected.daysLeft === 1 ? "day" : "days"} left)`}` : ""}`;
  const note = startDayNote(data.monthStartsOn);
  return (
    <div className="flex flex-col gap-4">
      <section aria-label="Months at a glance" className="flex flex-col gap-3 rounded-xl bg-card p-5 ring-1 ring-line2">
        <TrendBars periods={data.periods} plain={plain} selected={selected.key} onSelect={onSelect} />
        <p className="tabular text-body-sm text-ink">{summaryLine(selected)}</p>
        {selected.current ? <p className="text-footnote text-ink2">This month is still running, so its figures are partial.</p> : null}
        {history === "one" ? <p className="text-footnote text-ink2">Next month you'll see how it compares.</p> : null}
        {note ? <p className="text-footnote text-ink2">{note}</p> : null}
      </section>
      <div aria-busy={dimmed} className={cn("grid grid-cols-1 items-start gap-4 transition-opacity lg:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]", dimmed && "opacity-60")}>
        <CategoryTable rows={data.categories} categories={categories} usual={usual} heading={monthLabel} />
        <TopPayees payees={data.payees} heading={monthLabel} />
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
        actions={
          <div className="flex items-center gap-2">
            <Link to="/plan" aria-label="Back to Plan" className="grid size-10 place-items-center rounded-full bg-card text-ink2 ring-1 ring-line2 outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40">
              <ChevronLeft className="size-5" aria-hidden="true" />
            </Link>
            <RangeToggle
              value={months}
              onChange={(n) => {
                setMonths(n);
                setPeriod(undefined);
              }}
            />
          </div>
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
