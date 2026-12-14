import { useQuery } from "@tanstack/react-query";
import { dashboardQuery } from "../api/admin-dashboard-api";
import { ChartCard } from "./chart-card";
import { DayChart } from "./day-chart";

/** Above the Unmatched table, when the server sends a daily series: messages the parsers missed per day. The server keeps a running count per outline, not per day, so today this shows nothing. */
export function UnmatchedTrend() {
  const q = useQuery(dashboardQuery);
  const points = q.data?.unmatched.messagesLast14.map((x) => ({ date: x.date, values: [x.count] })) ?? [];
  if (points.length === 0) return null;
  return (
    <ChartCard title="Missed per day" loading={q.isPending} error={q.error} onRetry={() => void q.refetch()}>
      <DayChart points={points} seriesLabels={["Missed"]} fills={["bg-ink2"]} noun="missed messages" />
    </ChartCard>
  );
}
