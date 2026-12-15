import { useQuery } from "@tanstack/react-query";
import { dashboardQuery } from "../api/admin-dashboard-api";
import { sumDays } from "../utils/chart";
import { ChartCard } from "./chart-card";
import { DayChart } from "./day-chart";

/** Sign-ups for 30 days (the main chart, twice the width), and notifications for 14 split into sent to a phone and inbox only. Both plots are the same height, so the row reads as one band. */
export function OverviewCharts() {
  const q = useQuery(dashboardQuery);
  const d = q.data;
  const signups = d?.people.signupsLast30.map((x) => ({ date: x.date, values: [x.count] })) ?? [];
  const sent = d?.notifications.sentLast14.map((x) => ({ date: x.date, values: [x.sent, x.inboxOnly] })) ?? [];
  const common = { loading: q.isPending, error: q.error, onRetry: () => void q.refetch() };
  return (
    <div className="grid grid-cols-1 gap-4.5 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
      <ChartCard title="New people, last 30 days" figure={d ? sumDays(signups).toLocaleString("en-IN") : undefined} note="joined" {...common}>
        <DayChart points={signups} seriesLabels={["Joined"]} fills={["bg-ink2"]} noun="sign-ups" accent />
      </ChartCard>
      <ChartCard title="Notifications, last 14 days" figure={d ? sumDays(sent).toLocaleString("en-IN") : undefined} note="in all" {...common}>
        <DayChart points={sent} seriesLabels={["Sent to a phone", "Inbox only"]} fills={["bg-ink", "bg-ink3"]} noun="notifications" />
      </ChartCard>
    </div>
  );
}
