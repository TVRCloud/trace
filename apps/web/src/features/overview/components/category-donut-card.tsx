import { useQuery } from "@tanstack/react-query";
import type { Category } from "@trace/shared/categories";
import { formatWhole } from "@trace/shared/money";
import { PieChart } from "lucide-react";
import { useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { Panel, PanelHeader } from "@/components/layout/panel";
import { PanelSkeleton, PanelState, TitleBone } from "@/components/layout/panel-state";
import { Segmented } from "@/components/ui/segmented";
import { Skeleton } from "@/components/ui/skeleton";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { type Trends, trendsQuery } from "@/lib/trends";
import { type DonutInput, donutSlices } from "../utils/donut";
import { monthName } from "@trace/shared/transactions";
import { DonutRing } from "./donut-ring";

type Range = "month" | "year";

/** One row per category: this month's spending, or, for the year, the sum of the last 12 months of each category's history. */
function inputs(trends: Trends, range: Range, name: (id: string) => string): DonutInput[] {
  return trends.categories.map((c) => ({ id: c.categoryId, name: name(c.categoryId), value: range === "month" ? c.spent : c.history.reduce((s, v) => s + v, 0) }));
}

function DonutSkeleton() {
  return (
    <PanelSkeleton label="Loading spending by category">
      <TitleBone className="w-[55%]" />
      <div className="flex flex-wrap items-center gap-4.5">
        <Skeleton className="size-[9.375rem] shrink-0 rounded-full" />
        <div className="flex min-w-[8rem] flex-1 flex-col gap-3">
          {[0, 1, 2, 3, 4].map((i) => (
            <Skeleton key={i} className="h-4" />
          ))}
        </div>
      </div>
    </PanelSkeleton>
  );
}

/**
 * "Spending by category": a ring and legend for this month, or the last 12 months. Categories come from Trends (top-level, with
 * their sub-categories rolled in); the biggest four and "Other". Week is left out: no request carries spending by category for a week.
 */
export function CategoryDonutCard({ categories, today }: { categories: Map<string, Category>; today: string }) {
  const [range, setRange] = useState<Range>("month");
  const query = useQuery(trendsQuery(range === "year" ? 12 : 6));
  const { mask } = useHideBalance();
  return (
    <PanelState query={query} what="load your spending by category" skeleton={<DonutSkeleton />}>
      {(trends) => {
        const slices = donutSlices(inputs(trends, range, (id) => categories.get(id)?.name ?? "Other"));
        const total = slices.reduce((s, x) => s + x.value, 0);
        return (
          <Panel as="article" aria-labelledby="home-donut">
            <PanelHeader
              id="home-donut"
              title="Spending by category"
              subtitle={range === "month" ? `${monthName(Number(today.slice(5, 7)))} ${today.slice(0, 4)}` : "Last 12 months"}
              action={
                <Segmented
                  label="Range"
                  size="sm"
                  value={range}
                  onChange={setRange}
                  options={[
                    { value: "month", label: "Month" },
                    { value: "year", label: "Year" },
                  ]}
                />
              }
            />
            <p className="mt-0.5 text-caption2 text-ink2">Savings are not counted as spending.</p>
            {slices.length === 0 ? (
              <div className="mt-4">
                <EmptyState layout="inline" icon={PieChart} title="Nothing spent yet" body={range === "month" ? "Spending shows here as you add payments." : "No spending in the last 12 months."} />
              </div>
            ) : (
              <div className="mt-4 flex flex-wrap items-center gap-4.5">
                <DonutRing
                  slices={slices}
                  centre={
                    <div>
                      <div className="tabular font-display text-title3 leading-tight font-extrabold text-ink">{mask(formatWhole(total))}</div>
                      <div className="text-caption2 text-ink2">{range === "month" ? "spent this month" : "spent in a year"}</div>
                    </div>
                  }
                />
                <ul className="flex min-w-[8rem] flex-1 basis-32 flex-col gap-2.5 text-footnote font-semibold">
                  {slices.map((s) => (
                    <li key={s.key} className="flex items-center gap-2">
                      <span aria-hidden="true" className="size-[0.5625rem] shrink-0 rounded-[0.1875rem] ring-1 ring-line" style={{ backgroundColor: s.color }} />
                      <span className="min-w-0 truncate">{s.name}</span>
                      <span className="tabular ml-auto font-display font-extrabold">{mask(formatWhole(s.value))}</span>
                      <span className="tabular w-8 text-right text-ink2">{s.percent}%</span>
                    </li>
                  ))}
                </ul>
              </div>
            )}
          </Panel>
        );
      }}
    </PanelState>
  );
}
