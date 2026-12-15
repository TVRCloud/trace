import { useInfiniteQuery } from "@tanstack/react-query";
import { Megaphone } from "lucide-react";
import { useEffect } from "react";
import { CardError } from "@/components/feedback/card-error";
import { EmptyState } from "@/components/feedback/empty-state";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Button } from "@/components/ui/button";
import { Spinner } from "@/components/ui/spinner";
import { announcementsQuery } from "../api/admin-api";
import { Card } from "@/components/layout/card";
import { SentListItem } from "./sent-list-item";

/**
 * Sent messages, newest first, with "Show more" (keyset). Tells the page which one is first so it can show it when none
 * is chosen. Loading, empty and error each have their own state.
 */
export function SentList({ selectedId, onFirst, onNew }: { selectedId: string | undefined; onFirst: (id: string | undefined) => void; onNew: () => void }) {
  const query = useInfiniteQuery(announcementsQuery);
  const items = query.data?.pages.flatMap((p) => p.items) ?? [];
  const first = items[0]?.id;
  useEffect(() => onFirst(first), [first, onFirst]);
  const now = Date.now();
  if (!query.isPending && !query.isError && items.length === 0) {
    return (
      <EmptyState
        icon={Megaphone}
        title="Nothing sent yet"
        body="Messages you send appear here, with who got them and who read them."
        action={
          <Button onClick={onNew}>
            <Megaphone aria-hidden="true" /> New message
          </Button>
        }
      />
    );
  }
  return (
    <Card padding="none" aria-label="Sent messages">
      {query.isPending ? (
        <SkeletonRows count={5} label="Loading sent messages" className="p-1" />
      ) : query.isError && !query.data ? (
        <CardError error={query.error} what="load sent messages" onRetry={() => void query.refetch()} retrying={query.isRefetching} className="m-4" />
      ) : (
        <>
          <ul className="divide-y divide-line2">
            {items.map((a) => (
              <SentListItem key={a.id} item={a} selected={(selectedId ?? first) === a.id} now={now} />
            ))}
          </ul>
          {query.isFetchNextPageError ? <CardError error={query.error} what="load more messages" onRetry={() => void query.fetchNextPage()} retrying={query.isFetchingNextPage} className="m-3" /> : null}
          {query.hasNextPage && !query.isFetchNextPageError ? (
            <div className="border-t border-line2 p-3">
              <Button variant="secondary" size="sm" onClick={() => void query.fetchNextPage()} disabled={query.isFetchingNextPage}>
                {query.isFetchingNextPage ? <Spinner className="size-4" aria-label="Loading" /> : null}
                Show more
              </Button>
            </div>
          ) : null}
        </>
      )}
    </Card>
  );
}
