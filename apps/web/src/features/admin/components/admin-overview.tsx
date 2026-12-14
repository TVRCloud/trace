import { AdminOverviewStats } from "./admin-overview-stats";
import { OverviewCharts } from "./overview-charts";
import { QuickLinks } from "./quick-links";
import { RecentActivity } from "./recent-activity";

/** Console home: the figures that matter, two charts, what changed lately, and a way into every page. */
export function AdminOverview() {
  return (
    <div className="grid gap-4">
      <AdminOverviewStats />
      <OverviewCharts />
      <div className="grid grid-cols-1 items-start gap-4 xl:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]">
        <RecentActivity />
        <QuickLinks />
      </div>
    </div>
  );
}
