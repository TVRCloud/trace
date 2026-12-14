import { useQuery } from "@tanstack/react-query";
import { dashboardQuery } from "../api/admin-dashboard-api";
import { FigureBand } from "./figure-band";

const n = (v: number) => v.toLocaleString("en-IN");
const PLACEHOLDER = ["People", "New this week", "With push"].map((label) => ({ label, value: "" }));

/** Above the Users table, in one band: everyone, who joined this week, and who has a phone set up for push. */
export function UsersStrip() {
  const q = useQuery(dashboardQuery);
  const d = q.data;
  return (
    <FigureBand
      label="People figures"
      state={q.isPending ? "loading" : q.isError ? "error" : "ready"}
      error={q.error}
      onRetry={() => void q.refetch()}
      retrying={q.isRefetching}
      figures={
        d
          ? [
              { label: "People", value: n(d.people.total) },
              { label: "New this week", value: n(d.people.newLast7) },
              { label: "With push", value: n(d.push.peopleWithPush), note: `of ${n(d.people.total)} people` },
            ]
          : PLACEHOLDER
      }
    />
  );
}
