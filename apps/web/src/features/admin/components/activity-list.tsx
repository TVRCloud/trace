import { useInfiniteQuery } from "@tanstack/react-query";
import { History, SearchX } from "lucide-react";
import { useRef, useState } from "react";
import { CardError } from "@/components/feedback/card-error";
import { EmptyState } from "@/components/feedback/empty-state";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Button } from "@/components/ui/button";
import { SkeletonText } from "@/components/ui/skeleton-text";
import { Spinner } from "@/components/ui/spinner";
import { Table, TableBody, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { type AuditFilters, adminAuditInfiniteQuery } from "../api/admin-api";
import { auditActors } from "../utils/audit-entries";
import { Card } from "@/components/layout/card";
import { AdminTableScroll } from "./admin-table-scroll";
import { AuditFilterBar } from "./audit-filter-bar";
import { ListCardHeader } from "./list-card-header";
import { AuditRow } from "./audit-row";

const NONE: AuditFilters = { action: "", actor: "" };

/** The permanent admin activity log, newest first, 50 at a time (ADR 0021). The server filters by action and person, so a filter covers the whole log; "Load older" fetches more of what matches. */
export function ActivityList() {
  const [filters, setFilters] = useState<AuditFilters>(NONE);
  const query = useInfiniteQuery({ ...adminAuditInfiniteQuery(filters), placeholderData: (previous) => previous });
  const entries = query.data?.pages.flatMap((p) => p.entries) ?? [];
  // The people in the "Who" list are every one seen so far, so filtering to one doesn't empty the list.
  const seen = useRef(new Map<string, string>());
  for (const a of auditActors(entries)) seen.current.set(a.id, a.name);
  const actors = [...seen.current].map(([id, name]) => ({ id, name })).sort((a, b) => a.name.localeCompare(b.name, "en", { sensitivity: "base" }));
  const filtering = filters.action !== "" || filters.actor !== "";
  const now = Date.now();
  const caption = query.isPending ? (
    <SkeletonText>00 entries</SkeletonText>
  ) : query.data ? (
    `${entries.length === 0 ? "No" : entries.length} ${entries.length === 1 ? "entry" : "entries"}${query.hasNextPage ? ", older ones available" : ""}`
  ) : (
    ""
  );

  return (
    <div className="grid gap-4.5">
      <Card padding="none" aria-label="Admin activity" aria-busy={query.isPlaceholderData}>
        <ListCardHeader caption={caption}>
          <AuditFilterBar value={filters} onChange={setFilters} actors={actors} />
        </ListCardHeader>
        {query.isPending ? (
          <SkeletonRows count={6} label="Loading activity" className="p-1" />
        ) : query.isError && !query.data ? (
          <CardError error={query.error} what="load admin activity" onRetry={() => void query.refetch()} retrying={query.isRefetching} className="m-4" />
        ) : entries.length === 0 ? (
          filtering ? (
            <div className="grid justify-items-center gap-2 px-6 py-12 text-center">
              <SearchX className="size-6 text-ink3" aria-hidden="true" />
              <p className="text-subhead">Nothing matches these filters</p>
              <Button variant="secondary" size="sm" onClick={() => setFilters(NONE)}>
                Clear filters
              </Button>
            </div>
          ) : (
            <EmptyState icon={History} title="No activity yet" body="App control changes, sent messages and user-list views appear here." />
          )
        ) : (
          <>
            <AdminTableScroll label="Activity table">
              <Table className="table-fixed">
                <colgroup>
                  <col className="w-12" />
                  <col />
                  <col className="hidden w-40 md:table-column" />
                  <col className="w-32" />
                </colgroup>
                <TableHeader>
                  <TableRow className="hover:bg-transparent">
                    <TableHead>
                      <span className="sr-only">Details</span>
                    </TableHead>
                    <TableHead>What happened</TableHead>
                    <TableHead className="hidden md:table-cell">Who</TableHead>
                    <TableHead>When</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {entries.map((entry) => (
                    <AuditRow key={entry.id} entry={entry} now={now} />
                  ))}
                </TableBody>
              </Table>
            </AdminTableScroll>
            {query.isFetchNextPageError || query.hasNextPage ? (
              <div className="flex flex-wrap items-center justify-end gap-3 border-t border-line2 px-5 py-3">
                {query.isFetchNextPageError ? (
                  <CardError error={query.error} what="load older entries" onRetry={() => void query.fetchNextPage()} retrying={query.isFetchingNextPage} />
                ) : (
                  <Button variant="secondary" size="sm" onClick={() => void query.fetchNextPage()} disabled={query.isFetchingNextPage}>
                    {query.isFetchingNextPage ? <Spinner className="size-4" aria-label="Loading" /> : null}
                    Load older
                  </Button>
                )}
              </div>
            ) : null}
          </>
        )}
      </Card>
    </div>
  );
}
