import { useQuery } from "@tanstack/react-query";
import { dashboardQuery } from "../api/admin-dashboard-api";
import { sumDays } from "../utils/chart";
import { FigureBand } from "./figure-band";

const PLACEHOLDER = ["People", "With push", "Sent, last 14 days", "Waiting now", "Unmatched shapes"].map((label) => ({ label, value: "" }));
const n = (v: number) => v.toLocaleString("en-IN");

/** The five figures that matter, from one request, in one band: each cell links to where to act. */
export function AdminOverviewStats() {
  const q = useQuery(dashboardQuery);
  const d = q.data;
  const sent14 = d ? sumDays(d.notifications.sentLast14.map((x) => ({ date: x.date, values: [x.sent, x.inboxOnly] }))) : 0;
  return (
    <FigureBand
      label="Overview figures"
      state={q.isPending ? "loading" : q.isError ? "error" : "ready"}
      error={q.error}
      onRetry={() => void q.refetch()}
      retrying={q.isRefetching}
      figures={
        d
          ? [
              { label: "People", value: n(d.people.total), note: `${n(d.people.newLast7)} new this week`, to: "/admin/users" },
              { label: "With push", value: n(d.push.peopleWithPush), note: `${n(d.push.devices)} ${d.push.devices === 1 ? "device" : "devices"}`, to: "/admin/users" },
              { label: "Sent, last 14 days", value: n(sent14), to: "/admin/messages" },
              { label: "Waiting now", value: n(d.notifications.pending), to: "/admin/messages", search: { tab: "queue" } },
              { label: "Unmatched shapes", value: n(d.unmatched.shapes), to: "/admin/unmatched" },
            ]
          : PLACEHOLDER
      }
    />
  );
}
