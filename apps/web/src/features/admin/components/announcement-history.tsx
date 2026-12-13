import { useInfiniteQuery } from "@tanstack/react-query";
import { Megaphone } from "lucide-react";
import { CardError } from "@/components/feedback/card-error";
import { EmptyState } from "@/components/feedback/empty-state";
import { QueryState } from "@/components/feedback/query-state";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Button } from "@/components/ui/button";
import { Spinner } from "@/components/ui/spinner";
import { announcementsQuery } from "../api/admin-api";
import { AnnouncementRow } from "./announcement-row";

/** Messages sent so far, newest first, with "Show more" (keyset). Loading, empty and error each have their own state. */
export function AnnouncementHistory() {
  const query = useInfiniteQuery(announcementsQuery);
  const now = Date.now();
  const items = query.data?.pages.flatMap((p) => p.items) ?? [];
  return (
    <section aria-label="Sent messages" className="grid gap-3">
      <h2 className="text-headline">Sent messages</h2>
      <QueryState
        query={{ ...query, data: query.data, refetch: () => query.refetch() }}
        what="load sent messages"
        skeleton={<SkeletonRows count={4} label="Loading sent messages" />}
        isEmpty={(d) => d.pages.every((p) => p.items.length === 0)}
        empty={<EmptyState icon={Megaphone} title="Nothing sent yet" body="Messages you send to users appear here, with how many have read them." />}
      >
        {() => (
          <div className="rounded-xl bg-card px-5 py-1 ring-1 ring-line2">
            <ul className="divide-y divide-line2">
              {items.map((a) => (
                <AnnouncementRow key={a.id} item={a} now={now} />
              ))}
            </ul>
            {query.isFetchNextPageError ? (
              <CardError error={query.error} what="load more messages" onRetry={() => void query.fetchNextPage()} retrying={query.isFetchingNextPage} className="my-3" />
            ) : null}
            {query.hasNextPage && !query.isFetchNextPageError ? (
              <div className="py-3">
                <Button variant="secondary" onClick={() => void query.fetchNextPage()} disabled={query.isFetchingNextPage}>
                  {query.isFetchingNextPage ? <Spinner className="size-4" aria-label="Loading" /> : null}
                  Show more
                </Button>
              </div>
            ) : null}
          </div>
        )}
      </QueryState>
    </section>
  );
}
