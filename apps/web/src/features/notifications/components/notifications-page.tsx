import { HeaderAction } from "@/components/layout/header-action";
import { useInfiniteQuery, useQuery } from "@tanstack/react-query";
import { BellOff, CheckCheck } from "lucide-react";
import { useEffect, useRef } from "react";
import { CardError } from "@/components/feedback/card-error";
import { EmptyState } from "@/components/feedback/empty-state";
import { QueryState } from "@/components/feedback/query-state";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Card } from "@/components/layout/card";
import { ListGroupHeader } from "@/components/layout/list-group-header";
import { PageHeader } from "@/components/layout/page-header";
import { Button } from "@/components/ui/button";
import { Spinner } from "@/components/ui/spinner";
import { useCanWrite } from "@/hooks/use-can-write";
import { FALLBACK_SETTINGS, settingsQuery } from "@/lib/settings";
import { notificationsQuery } from "../api/notifications-api";
import { useNotificationActions } from "../hooks/use-notification-actions";
import { groupByDay } from "../utils/group-by-day";
import { anyUnread } from "../utils/inbox-cache";
import { NotificationRow } from "./notification-row";

/**
 * The inbox (route /notifications, ADR 0038), newest first, 30 a page with "Load more" (keyset). The bell opens it on
 * every window size. Loading shows row skeletons, an empty inbox says "Nothing new", a failed read says so with
 * Retry, and a failed "Load more" keeps the rows with its own Retry. Deletes and "Mark all as read" need a connection.
 */
export function NotificationsPage() {
  const query = useInfiniteQuery(notificationsQuery);
  const { open, readAll, remove } = useNotificationActions();
  const { canWrite, reason } = useCanWrite("change your notifications");
  // Days are counted in the settings time zone, like the rest of the app.
  const timeZone = useQuery(settingsQuery).data?.timezone ?? FALLBACK_SETTINGS.timezone;
  const items = query.data?.pages.flatMap((p) => p.items) ?? [];
  const hasUnread = query.data ? anyUnread(query.data) : false;
  // One clock for the page's relative times; a page left open re-reads them when it refreshes.
  const now = useRef(Date.now());
  useEffect(() => {
    now.current = Date.now();
  }, [query.dataUpdatedAt]);

  return (
    <>
      <PageHeader
        back={{ to: "/overview", label: "Back to Home" }}
        title="Notifications"
        subtitle="Bill reminders, budget warnings and your weekly recap."
        compact={hasUnread ? <HeaderAction variant="secondary" icon={<CheckCheck />} label="Mark all as read" onClick={() => readAll.mutate()} disabled={!canWrite || readAll.isPending} /> : null}
      />
      <div className="grid gap-4.5">
        <QueryState
          query={{ ...query, data: query.data, refetch: () => query.refetch() }}
          what="load your notifications"
          skeleton={
            <Card padding="list">
              <SkeletonRows count={5} label="Loading notifications" />
            </Card>
          }
          isEmpty={(d) => d.pages.every((p) => p.items.length === 0)}
          empty={<EmptyState icon={BellOff} title="Nothing new" body="Bill reminders, budget warnings and your weekly recap show up here." />}
        >
          {() => (
            <>
              {!canWrite ? <p className="px-1 text-footnote text-ink2">{reason}</p> : null}
              <Card padding="list">
                {groupByDay(items, now.current, timeZone).map((g) => (
                  <section key={g.label} aria-label={g.label}>
                    <ListGroupHeader title={g.label} sticky />
                    <ul className="grid grid-cols-[repeat(auto-fill,minmax(min(100%,30rem),1fr))] gap-x-2">
                      {g.items.map((n) => (
                        <NotificationRow key={n.id} item={n} now={now.current} onOpen={() => open(n)} onDelete={() => remove.mutate(n.id)} canWrite={canWrite} reason={reason} />
                      ))}
                    </ul>
                  </section>
                ))}
              </Card>
              {query.isFetchNextPageError ? <CardError error={query.error} what="load more notifications" onRetry={() => void query.fetchNextPage()} retrying={query.isFetchingNextPage} /> : null}
              {query.hasNextPage && !query.isFetchNextPageError ? (
                <div className="flex justify-center">
                  <Button variant="secondary" onClick={() => void query.fetchNextPage()} disabled={query.isFetchingNextPage}>
                    {query.isFetchingNextPage ? <Spinner className="size-4" aria-label="Loading" /> : null}
                    Load more
                  </Button>
                </div>
              ) : null}
            </>
          )}
        </QueryState>
      </div>
    </>
  );
}
