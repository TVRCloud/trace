import { useInfiniteQuery } from "@tanstack/react-query";
import { Megaphone } from "lucide-react";
import { CardError } from "@/components/feedback/card-error";
import { EmptyState } from "@/components/feedback/empty-state";
import { QueryState } from "@/components/feedback/query-state";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Button } from "@/components/ui/button";
import { Spinner } from "@/components/ui/spinner";
import { Table, TableBody, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { announcementsQuery } from "../api/admin-api";
import { AdminCard } from "./admin-card";
import { AnnouncementRow } from "./announcement-row";

/** Messages sent so far, newest first, with "Show more" (keyset). Loading, empty and error each have their own state. */
export function AnnouncementHistory() {
  const query = useInfiniteQuery(announcementsQuery);
  const now = Date.now();
  const items = query.data?.pages.flatMap((p) => p.items) ?? [];
  return (
    <section aria-labelledby="sent-heading" className="grid gap-3">
      <h2 id="sent-heading" className="text-headline">
        Sent messages
      </h2>
      <QueryState
        query={{ ...query, data: query.data, refetch: () => query.refetch() }}
        what="load sent messages"
        skeleton={<SkeletonRows count={4} label="Loading sent messages" />}
        isEmpty={(d) => d.pages.every((p) => p.items.length === 0)}
        empty={<EmptyState icon={Megaphone} title="Nothing sent yet" body="Messages you send appear here, with how many people have read them." />}
      >
        {() => (
          <AdminCard>
            <Table>
              <TableHeader>
                <TableRow className="hover:bg-transparent">
                  <TableHead>Message</TableHead>
                  <TableHead className="hidden md:table-cell">Audience</TableHead>
                  <TableHead>Read</TableHead>
                  <TableHead className="hidden lg:table-cell">Sent by</TableHead>
                  <TableHead className="hidden sm:table-cell">When</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {items.map((a) => (
                  <AnnouncementRow key={a.id} item={a} now={now} />
                ))}
              </TableBody>
            </Table>
            {query.isFetchNextPageError ? (
              <CardError error={query.error} what="load more messages" onRetry={() => void query.fetchNextPage()} retrying={query.isFetchingNextPage} className="m-3" />
            ) : null}
            {query.hasNextPage && !query.isFetchNextPageError ? (
              <div className="border-t border-line2 p-3">
                <Button variant="secondary" size="sm" onClick={() => void query.fetchNextPage()} disabled={query.isFetchingNextPage}>
                  {query.isFetchingNextPage ? <Spinner className="size-4" aria-label="Loading" /> : null}
                  Show more
                </Button>
              </div>
            ) : null}
          </AdminCard>
        )}
      </QueryState>
    </section>
  );
}
