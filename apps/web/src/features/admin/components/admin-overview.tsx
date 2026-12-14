import { useQuery } from "@tanstack/react-query";
import { cn } from "@/lib/utils";
import { adminMeQuery } from "../api/admin-api";
import { canSendMessages } from "../utils/admin-links";
import { AdminOverviewStats } from "./admin-overview-stats";
import { OverviewCharts } from "./overview-charts";
import { QueueSummary } from "./queue-summary";
import { RecentActivity } from "./recent-activity";
import { YourAccess } from "./your-access";

/**
 * Console home: the figures that matter, the main chart beside a smaller one, then what changed lately beside the delivery
 * queue (only for admins who may send messages; without it, recent activity takes the full row), and what this admin may
 * do. The sidebar already lists every admin page, so there is no second menu here.
 */
export function AdminOverview() {
  const { data: me } = useQuery(adminMeQuery);
  const queue = me ? canSendMessages(me.permissions) : false;
  return (
    <div className="grid gap-4.5">
      <AdminOverviewStats />
      <OverviewCharts />
      <div className={cn("grid grid-cols-1 gap-4.5", queue && "xl:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]")}>
        <RecentActivity />
        {queue ? <QueueSummary /> : null}
      </div>
      {me ? <YourAccess me={me} /> : null}
    </div>
  );
}
