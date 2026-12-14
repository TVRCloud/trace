import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { BellRing } from "lucide-react";
import { CardError } from "@/components/feedback/card-error";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { queueQuery } from "../api/admin-dashboard-api";
import { queueKindLabel, reasonLabel } from "../utils/delivery";
import { AdminCard } from "./admin-card";
import { StatusPill } from "./status-pill";

const SHOWN = 4;
const n = (v: number) => v.toLocaleString("en-IN");

/** The delivery queue in brief for the console home: the four counts and the largest waiting groups, with a link to the full queue. Only for admins who may send messages. */
export function QueueSummary() {
  const q = useQuery(queueQuery);
  const counts = q.data?.counts;
  const cells = [
    { label: "Quiet hours", value: counts?.quietHours },
    { label: "Over limit", value: counts?.dailyCap },
    { label: "Due now", value: counts?.dueNow },
    { label: "Retrying", value: counts?.retrying },
  ];
  return (
    <AdminCard aria-labelledby="queue-summary" className="flex h-full flex-col">
      <div className="flex items-center justify-between gap-3 px-5 pt-5 pb-3">
        <h2 id="queue-summary" className="text-headline">
          Delivery queue
        </h2>
        <Link to="/admin/messages" search={{ tab: "queue" }} className="rounded-sm text-subhead text-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
          Open queue
        </Link>
      </div>
      {q.isPending ? (
        <SkeletonRows count={4} label="Loading the delivery queue" className="px-2" />
      ) : q.isError && !q.data ? (
        <CardError error={q.error} what="load the delivery queue" onRetry={() => void q.refetch()} retrying={q.isRefetching} className="m-5 mt-1" />
      ) : (
        <>
          <dl className="grid grid-cols-2 gap-x-4 gap-y-3 px-5 pb-4 sm:grid-cols-4">
            {cells.map((c) => (
              <div key={c.label}>
                <dt className="text-footnote text-ink2">{c.label}</dt>
                <dd className="tabular font-display text-title2">{c.value === undefined ? "" : n(c.value)}</dd>
              </div>
            ))}
          </dl>
          {q.data!.groups.length === 0 ? (
            <p className="flex flex-1 items-start gap-2 border-t border-line2 px-5 py-4 text-body-sm text-ink2">
              <BellRing className="mt-0.5 size-4 shrink-0" aria-hidden="true" /> Nothing waiting. Every notification has gone out.
            </p>
          ) : (
            <ul className="flex-1 divide-y divide-line2 border-t border-line2">
              {q.data!.groups.slice(0, SHOWN).map((g) => (
                <li key={g.key} className="flex items-center justify-between gap-3 px-5 py-3">
                  <div className="min-w-0">
                    <p className="truncate text-body-sm">{g.label}</p>
                    <p className="tabular truncate text-footnote text-ink2">
                      {queueKindLabel(g.kind)}, {n(g.people)} {g.people === 1 ? "person" : "people"}
                    </p>
                  </div>
                  <StatusPill {...reasonLabel(g.reason)} />
                </li>
              ))}
            </ul>
          )}
        </>
      )}
    </AdminCard>
  );
}
