import { useQuery } from "@tanstack/react-query";
import { CardError } from "@/components/feedback/card-error";
import { Skeleton } from "@/components/ui/skeleton";
import { announcementDetailQuery } from "../api/admin-dashboard-api";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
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
      <Card aria-busy="true" aria-label="Loading message">
        <Skeleton className="h-6 w-1/2" />
        <Skeleton className="h-4 w-4/5" />
        <Skeleton className="h-24 w-full" />
      </Card>
    );
  }
  if (isError || !data) {
    return (
      <Card aria-label="Message">
        <CardError error={error} what="load this message" onRetry={() => void refetch()} retrying={isRefetching} />
      </Card>
    );
  }
  return (
    <div className="grid min-w-0 gap-4.5">
      <Card aria-label="Message">
        <DetailMeta announcement={data.announcement} />
      </Card>
      <FunnelTiles funnel={data.funnel} />
      <Card aria-label="Delivery">
        <CardHeader title="Where everyone stands" />
        <FunnelBar funnel={data.funnel} />
      </Card>
      <Card padding="none" aria-labelledby="people-heading">
        <div className="px-5 pt-5 pb-2">
          <CardHeader id="people-heading" title="People" />
        </div>
        <RecipientsTable id={id} total={data.funnel.recipients} />
      </Card>
    </div>
  );
}
