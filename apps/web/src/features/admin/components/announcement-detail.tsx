import { useQuery } from "@tanstack/react-query";
import { CardError } from "@/components/feedback/card-error";
import { Skeleton } from "@/components/ui/skeleton";
import { announcementDetailQuery } from "../api/admin-dashboard-api";
import { AdminCard } from "./admin-card";
import { DetailMeta } from "./detail-meta";
import { FunnelBar } from "./funnel-bar";
import { FunnelTiles } from "./funnel-tiles";
import { RecipientsTable } from "./recipients-table";

/** One sent message in full: what it said and how, the four numbers, the bar, and the people. */
export function AnnouncementDetailView({ id }: { id: string }) {
  const { data, isPending, isError, error, refetch, isRefetching } = useQuery({
    ...announcementDetailQuery(id),
    // While anything still waits, look again every 10 seconds (TanStack pauses this while the tab is hidden).
    refetchInterval: (query) => ((query.state.data?.funnel.waiting ?? 0) > 0 ? 10_000 : false),
    refetchIntervalInBackground: false,
  });
  if (isPending) {
    return (
      <AdminCard aria-busy="true" aria-label="Loading message" className="grid gap-4 p-5">
        <Skeleton className="h-6 w-1/2" />
        <Skeleton className="h-4 w-4/5" />
        <Skeleton className="h-24 w-full" />
      </AdminCard>
    );
  }
  if (isError || !data) {
    return (
      <AdminCard aria-label="Message" className="p-4">
        <CardError error={error} what="load this message" onRetry={() => void refetch()} retrying={isRefetching} />
      </AdminCard>
    );
  }
  return (
    <div className="grid min-w-0 gap-3">
      <AdminCard aria-label="Message" className="p-5">
        <DetailMeta announcement={data.announcement} />
      </AdminCard>
      <FunnelTiles funnel={data.funnel} />
      <AdminCard aria-label="Delivery" className="grid gap-3 p-4">
        <h3 className="text-headline">Where everyone stands</h3>
        <FunnelBar funnel={data.funnel} />
      </AdminCard>
      <AdminCard aria-labelledby="people-heading">
        <h3 id="people-heading" className="px-4 pt-4 pb-2 text-headline">
          People
        </h3>
        <RecipientsTable id={id} total={data.funnel.recipients} />
      </AdminCard>
    </div>
  );
}
