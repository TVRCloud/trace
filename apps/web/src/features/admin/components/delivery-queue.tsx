import { useQuery } from "@tanstack/react-query";
import { BellRing } from "lucide-react";
import { CardError } from "@/components/feedback/card-error";
import { EmptyState } from "@/components/feedback/empty-state";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { queueQuery } from "../api/admin-dashboard-api";
import { Card } from "@/components/layout/card";
import { AdminTableScroll } from "./admin-table-scroll";
import { QueueLiveLine } from "./queue-live-line";
import { QueueStrip } from "./queue-strip";
import { QueueTable } from "./queue-table";

/**
 * The delivery queue: what is waiting to go to phones and why. Four counts, a live line, and the groups. It refreshes
 * itself every 30 seconds while the tab is showing.
 */
export function DeliveryQueue() {
  const q = useQuery(queueQuery);
  return (
    <div className="grid gap-4.5">
      <QueueStrip counts={q.data?.counts} loading={q.isPending} failed={q.isError && !q.data} onRetry={() => void q.refetch()} />
      {q.data ? <QueueLiveLine lastPushAt={q.data.lastPushAt} nextAt={q.data.nextAt} fetching={q.isFetching} /> : null}
      <Card padding="none" aria-label="Waiting to go out">
        {q.isPending ? (
          <SkeletonRows count={4} label="Loading the delivery queue" className="p-1" />
        ) : q.isError && !q.data ? (
          <CardError error={q.error} what="load the delivery queue" onRetry={() => void q.refetch()} retrying={q.isRefetching} className="m-4" />
        ) : q.data!.groups.length === 0 ? (
          <EmptyState icon={BellRing} title="Nothing waiting" body="Every notification has gone out. Anything held for quiet hours or over the daily limit appears here." />
        ) : (
          <AdminTableScroll label="Waiting to go out">
            <QueueTable groups={q.data!.groups} now={Date.now()} />
          </AdminTableScroll>
        )}
      </Card>
    </div>
  );
}
