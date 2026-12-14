import { useQuery } from "@tanstack/react-query";
import { dashboardQuery } from "../api/admin-dashboard-api";
import { sumDays } from "../utils/chart";
import { ChartCard } from "./chart-card";
import { DayChart } from "./day-chart";

/** Sign-ups for 30 days, and notifications for 14 split into sent to a phone and inbox only. */
export function OverviewCharts() {
  const q = useQuery(dashboardQuery);
  const d = q.data;
  const signups = d?.people.signupsLast30.map((x) => ({ date: x.date, values: [x.count] })) ?? [];
  const sent = d?.notifications.sentLast14.map((x) => ({ date: x.date, values: [x.sent, x.inboxOnly] })) ?? [];
  const common = { loading: q.isPending, error: q.error, onRetry: () => void q.refetch() };
  return (
    <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
      <ChartCard title="New people, last 30 days" figure={d ? sumDays(signups).toLocaleString("en-IN") : undefined} note="joined" {...common}>
        <DayChart points={signups} seriesLabels={["Joined"]} fills={["fill-ink2"]} noun="sign-ups" />
      </ChartCard>
      <ChartCard title="Notifications, last 14 days" figure={d ? sumDays(sent).toLocaleString("en-IN") : undefined} note="in all" {...common}>
        <DayChart points={sent} seriesLabels={["Sent to a phone", "Inbox only"]} fills={["fill-ink", "fill-ink3"]} noun="notifications" />
      </ChartCard>
    </div>
  );
}
