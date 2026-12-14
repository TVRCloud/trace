import { useQuery } from "@tanstack/react-query";
import { MessageSquareOff, Shapes } from "lucide-react";
import { dashboardQuery } from "../api/admin-dashboard-api";
import { sumDays } from "../utils/chart";
import { StatTile } from "@/components/layout/stat-tile";
import { ChartCard } from "./chart-card";
import { DayChart } from "./day-chart";
import { StatStrip } from "@/components/layout/stat-strip";

/** Above the Unmatched table: how many shapes, how many messages arrived in 14 days, and the daily trend. */
export function UnmatchedStrip() {
  const q = useQuery(dashboardQuery);
  const d = q.data;
  const points = d?.unmatched.messagesLast14.map((x) => ({ date: x.date, values: [x.count] })) ?? [];
  const common = { state: q.isPending ? ("loading" as const) : q.isError ? ("error" as const) : ("ready" as const), onRetry: () => void q.refetch() };
  // The server keeps a running count per outline, not per day: with no daily series there is nothing to plot.
  const trend = points.length > 0;
  return (
    <div className={trend ? "grid grid-cols-1 gap-4.5 lg:grid-cols-[minmax(0,1fr)_minmax(0,2fr)]" : undefined}>
      <StatStrip>
        <StatTile icon={Shapes} label="Shapes" value={d ? d.unmatched.shapes.toLocaleString("en-IN") : ""} note="Different message outlines" {...common} />
        {trend ? <StatTile icon={MessageSquareOff} label="Last 14 days" value={sumDays(points).toLocaleString("en-IN")} note="Messages the parsers missed" {...common} /> : null}
      </StatStrip>
      {trend ? (
        <ChartCard title="Missed per day" loading={q.isPending} error={q.error} onRetry={() => void q.refetch()}>
          <DayChart points={points} seriesLabels={["Missed"]} fills={["fill-ink2"]} noun="missed messages" />
        </ChartCard>
      ) : null}
    </div>
  );
}
