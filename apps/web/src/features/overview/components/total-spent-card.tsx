import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { formatWhole } from "@trace/shared/money";
import { ChevronDown } from "lucide-react";
import { useMemo, useState } from "react";
import { Panel, PanelHeader } from "@/components/layout/panel";
import { PanelSkeleton, PanelState, TitleBone } from "@/components/layout/panel-state";
import { Skeleton } from "@/components/ui/skeleton";
import { type TrendsMonths, type TrendsPeriod, trendsQuery } from "@/lib/trends";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { averageSpent, chartBars, rangeText, spentOf, trackedSpending } from "../utils/bars";
import { SpentBars } from "./spent-bars";

function TotalSpentSkeleton() {
  return (
    <PanelSkeleton label="Loading total spent" className="flex flex-col @3xl:col-span-2 @min-[60rem]:col-span-1">
      <TitleBone />
      <Skeleton className="h-8 w-[55%]" />
      <Skeleton className="min-h-[11.25rem] flex-1" />
    </PanelSkeleton>
  );
}

/** "Total spent": the last 6 (or 12) months as stacked bars, spent and kept, from Trends' monthly totals. With fewer than two months of payments, the figure alone. */
export function TotalSpentCard() {
  const [months, setMonths] = useState<TrendsMonths>(6);
  const query = useQuery({ ...trendsQuery(months), placeholderData: keepPreviousData });
  return (
    <PanelState query={query} what="load your monthly totals" skeleton={<TotalSpentSkeleton />}>
      {(trends) => <TotalSpentBody periods={trends.periods} firstDate={trends.firstDate} months={months} onToggle={() => setMonths(months === 6 ? 12 : 6)} />}
    </PanelState>
  );
}

function TotalSpentBody({ periods, firstDate, months, onToggle }: { periods: TrendsPeriod[]; firstDate: string | null; months: TrendsMonths; onToggle: () => void }) {
  const { hidden, mask } = useHideBalance();
  const { bars, ticks } = useMemo(() => chartBars(periods), [periods]);
  const current = periods.find((p) => p.current)?.key ?? bars.at(-1)?.key ?? "";
  const [picked, setPicked] = useState<string | null>(null);
  const active = picked && bars.some((b) => b.key === picked) ? picked : current;
  // An average needs two months of payments; with fewer, just this month's spending.
  const tracked = trackedSpending(periods, firstDate);
  const shownPeriod = periods.find((p) => p.key === current);
  const averaged = tracked.length > 1;
  const figure = averaged ? averageSpent(tracked) : shownPeriod ? spentOf(shownPeriod) : 0;
  return (
    <Panel as="article" aria-labelledby="home-total-spent" className="flex min-w-0 flex-col @3xl:col-span-2 @min-[60rem]:col-span-1">
      <PanelHeader
        id="home-total-spent"
        title="Total spent"
        subtitle={averaged ? `Spent and kept, ${rangeText(periods.map((p) => p.key))}` : undefined}
        action={!averaged ? null : 
          <button type="button" onClick={onToggle} aria-label={`Last ${months} months, show last ${months === 6 ? 12 : 6} months`} className="inline-flex items-center gap-1 rounded-full bg-well px-3 py-1.5 text-caption2 font-bold text-ink ring-1 ring-line2 outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40 pointer-coarse:min-h-11">
            Last {months} months
            <ChevronDown className="size-3.5" aria-hidden="true" />
          </button>
        }
      />
      <div className="mt-3.5 flex flex-wrap items-center justify-between gap-2">
        <p>
          <span className="tabular font-display text-title2 leading-tight font-extrabold text-ink">{mask(formatWhole(figure))}</span>
          <span className="text-footnote font-semibold text-ink2">{averaged ? " a month on average" : " spent so far this month"}</span>
        </p>
        {averaged ? (
          <p className="flex gap-3 text-caption2 font-semibold text-ink">
            <span className="flex items-center gap-1.5">
              <span aria-hidden="true" className="size-[0.4375rem] rounded-full bg-hero" />
              Spent
            </span>
            <span className="flex items-center gap-1.5">
              <span aria-hidden="true" className="size-[0.4375rem] rounded-full bg-ink" />
              Kept
            </span>
          </p>
        ) : null}
      </div>
      {averaged ? (
        <>
          <p className="mt-0.5 text-caption2 text-ink2">Savings are not counted as spending.</p>
          <SpentBars bars={bars} ticks={ticks} active={active} onActive={setPicked} hidden={hidden} />
        </>
      ) : (
        <p className="mt-2 text-body-sm text-ink2">The chart starts when you have two months.</p>
      )}
    </Panel>
  );
}
