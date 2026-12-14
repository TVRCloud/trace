import { useQuery } from "@tanstack/react-query";
import { Hourglass, MessageSquareOff, Send, Smartphone, Users } from "lucide-react";
import { dashboardQuery } from "../api/admin-dashboard-api";
import { sumDays } from "../utils/chart";
import { StatTile } from "@/components/layout/stat-tile";
import { StatStrip } from "@/components/layout/stat-strip";

const n = (v: number) => v.toLocaleString("en-IN");

/** The five figures that matter, from one request: each tile says what it counts and links to where to act. */
export function AdminOverviewStats() {
  const q = useQuery(dashboardQuery);
  const d = q.data;
  const common = { state: q.isPending ? ("loading" as const) : q.isError ? ("error" as const) : ("ready" as const), onRetry: () => void q.refetch() };
  const sent14 = d ? sumDays(d.notifications.sentLast14.map((x) => ({ date: x.date, values: [x.sent, x.inboxOnly] }))) : 0;
  return (
    <StatStrip>
      <StatTile icon={Users} label="People" value={d ? n(d.people.total) : ""} note={d ? `${n(d.people.newLast7)} new this week` : "See everyone"} to="/admin/users" {...common} />
      <StatTile icon={Smartphone} label="Phones with push" value={d ? n(d.push.peopleWithPush) : ""} note={d ? `${n(d.push.devices)} ${d.push.devices === 1 ? "device" : "devices"}, of ${n(d.people.total)} people` : "People with a phone"} to="/admin/users" {...common} />
      <StatTile icon={Send} label="Sent, last 14 days" value={d ? n(sent14) : ""} note="Notifications, phone or inbox" to="/admin/messages" {...common} />
      <StatTile icon={Hourglass} label="Waiting now" value={d ? n(d.notifications.pending) : ""} note="See the delivery queue" to="/admin/messages" search={{ tab: "queue" }} {...common} />
      <StatTile icon={MessageSquareOff} label="Unmatched shapes" value={d ? n(d.unmatched.shapes) : ""} note="Bank messages the parsers missed" to="/admin/unmatched" {...common} />
    </StatStrip>
  );
}

