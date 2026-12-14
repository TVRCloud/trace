import { useQuery } from "@tanstack/react-query";
import { Smartphone, UserPlus, Users } from "lucide-react";
import { dashboardQuery } from "../api/admin-dashboard-api";
import { StatTile } from "@/components/layout/stat-tile";
import { StatStrip } from "@/components/layout/stat-strip";

/** Above the Users table: everyone, who joined this week, and who has a phone set up for push. */
export function UsersStrip() {
  const q = useQuery(dashboardQuery);
  const d = q.data;
  const common = { state: q.isPending ? ("loading" as const) : q.isError ? ("error" as const) : ("ready" as const), onRetry: () => void q.refetch() };
  return (
    <StatStrip>
      <StatTile icon={Users} label="People" value={d ? d.people.total.toLocaleString("en-IN") : ""} note="Everyone with an account" {...common} />
      <StatTile icon={UserPlus} label="New this week" value={d ? d.people.newLast7.toLocaleString("en-IN") : ""} note="Joined in the last 7 days" {...common} />
      <StatTile icon={Smartphone} label="With push" value={d ? d.push.peopleWithPush.toLocaleString("en-IN") : ""} note="Have a phone set up for alerts" {...common} />
    </StatStrip>
  );
}
