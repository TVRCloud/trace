import { useQuery } from "@tanstack/react-query";
import { Smartphone, UserPlus, Users } from "lucide-react";
import { dashboardQuery } from "../api/admin-dashboard-api";
import { AdminStatTile } from "./admin-stat-tile";
import { StatStrip } from "./stat-strip";

/** Above the Users table: everyone, who joined this week, and who has a phone set up for push. */
export function UsersStrip() {
  const q = useQuery(dashboardQuery);
  const d = q.data;
  const common = { loading: q.isPending, failed: q.isError, onRetry: () => void q.refetch() };
  return (
    <StatStrip>
      <AdminStatTile icon={Users} label="People" value={d ? d.people.total.toLocaleString("en-IN") : ""} note="Everyone with an account" {...common} />
      <AdminStatTile icon={UserPlus} label="New this week" value={d ? d.people.newLast7.toLocaleString("en-IN") : ""} note="Joined in the last 7 days" {...common} />
      <AdminStatTile icon={Smartphone} label="With push" value={d ? d.push.peopleWithPush.toLocaleString("en-IN") : ""} note="Have a phone set up for alerts" {...common} />
    </StatStrip>
  );
}
