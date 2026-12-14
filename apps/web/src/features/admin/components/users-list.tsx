import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { Megaphone, SearchX, Users } from "lucide-react";
import { useId } from "react";
import { CardError } from "@/components/feedback/card-error";
import { EmptyState } from "@/components/feedback/empty-state";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Button, buttonVariants } from "@/components/ui/button";
import { Table, TableBody, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { cn } from "@/lib/utils";
import { adminMeQuery } from "../api/admin-api";
import { useUsersPage } from "../hooks/use-users-page";
import { canSendMessages } from "../utils/admin-links";
import { rangeText } from "../utils/table";
import { AdminActions } from "./admin-actions";
import { Card } from "@/components/layout/card";
import { AdminSearchInput } from "./admin-search-input";
import { AdminTableScroll } from "./admin-table-scroll";
import { AdminToolbar } from "./admin-toolbar";
import { SortHead } from "./sort-head";
import { TablePager } from "./table-pager";
import { UserRow } from "./user-row";
import { UsersStrip } from "./users-strip";

/**
 * Every user (ADR 0021): name, email, role, joined, last seen. Never their accounts or money. Needs users.read; every
 * list the server sends goes into the activity log, so sorting happens here, on the page already loaded.
 */
export function UsersList() {
  const page = useUsersPage();
  const searchId = useId();
  const { data: me } = useQuery(adminMeQuery);
  const canMessage = me ? canSendMessages(me.permissions) : false;
  const { data, isPending, isError, error, refetch, isRefetching, isPlaceholderData } = page.query;
  const now = Date.now();

  return (
    <div className="grid gap-4.5">
      <UsersStrip />
      {canMessage ? (
        <AdminActions>
          <Link to="/admin/messages" className={buttonVariants({ variant: "secondary" })}>
            <Megaphone aria-hidden="true" /> New message
          </Link>
        </AdminActions>
      ) : null}
      <AdminToolbar aria-label="Filter users">
        <AdminSearchInput id={searchId} label="Search users" value={page.text} onChange={(e) => page.setText(e.target.value)} placeholder="Search by name or email" className="flex-1 sm:max-w-md" />
      </AdminToolbar>
      <Card padding="none" aria-label="Users" aria-busy={isPlaceholderData}>
        {isPending ? (
          <SkeletonRows count={6} label="Loading users" className="p-1" />
        ) : isError || !data ? (
          <CardError error={error} what="load users" onRetry={() => void refetch()} retrying={isRefetching} className="m-4" />
        ) : data.users.length === 0 ? (
          page.q ? (
            <div className="grid justify-items-center gap-2 px-6 py-12 text-center">
              <SearchX className="size-6 text-ink3" aria-hidden="true" />
              <p className="text-subhead">No users match “{page.q}”</p>
              <p className="text-footnote text-ink2">Try part of a name or email.</p>
              <Button variant="secondary" size="sm" onClick={() => page.setText("")}>
                Clear search
              </Button>
            </div>
          ) : (
            <EmptyState icon={Users} title="No users yet" body="People who create an account appear here." />
          )
        ) : (
          <>
            <p className="px-5 pt-4 pb-2 text-footnote text-ink2" aria-live="polite">
              {data.total.toLocaleString("en-IN")} {data.total === 1 ? "person" : "people"}
              {page.q ? ` matching “${page.q}”` : ""}
            </p>
            <AdminTableScroll label="Users table" className={cn("transition-opacity", isPlaceholderData && "opacity-60")}>
              <Table>
                <TableHeader>
                  <TableRow className="hover:bg-transparent">
                    <SortHead sortKey="name" sort={page.sort} onSort={page.setSort}>
                      Person
                    </SortHead>
                    <SortHead sortKey="role" sort={page.sort} onSort={page.setSort}>
                      Role
                    </SortHead>
                    <SortHead sortKey="joined" sort={page.sort} onSort={page.setSort} className="hidden sm:table-cell">
                      Joined
                    </SortHead>
                    <SortHead sortKey="lastSeen" sort={page.sort} onSort={page.setSort} className="hidden md:table-cell">
                      Last seen
                    </SortHead>
                    <TableHead className="w-px">
                      <span className="sr-only">Actions</span>
                    </TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {page.users.map((u) => (
                    <UserRow key={u.id} user={u} canMessage={canMessage} now={now} />
                  ))}
                </TableBody>
              </Table>
            </AdminTableScroll>
            <TablePager
              range={`${rangeText(page.pageIndex, page.pageSize, data.users.length, data.total)}${page.sort ? ". Sorted within this page" : ""}`}
              hasPrevious={page.hasPrevious}
              hasNext={page.hasNext}
              onPrevious={page.previous}
              onNext={page.next}
              busy={isPlaceholderData}
            />
          </>
        )}
      </Card>
    </div>
  );
}
