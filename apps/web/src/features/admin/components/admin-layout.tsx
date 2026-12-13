import { useQuery } from "@tanstack/react-query";
import { Outlet, useRouterState } from "@tanstack/react-router";
import { useState } from "react";
import { PageError } from "@/components/feedback/page-error";
import { PageHeader } from "@/components/layout/page-header";
import { Skeleton } from "@/components/ui/skeleton";
import { adminMeQuery } from "../api/admin-api";
import { AdminActionsContext } from "../hooks/admin-actions-context";
import { adminLinkFor } from "../utils/admin-links";
import { AdminForbidden } from "./admin-forbidden";
import { AdminNav } from "./admin-nav";

/**
 * The admin console's frame (ADR 0021): asks the server who you are first and shows nothing else until it answers. A
 * non-admin gets the "no access" page; the API refuses them on every route regardless. Then a header (the page's title,
 * one line on what it is for, its main action top right) over a side menu and the page. Under 1024 px the menu is a
 * row above the page that scrolls sideways.
 */
export function AdminLayout() {
  const { data: me, isPending, isError, error, refetch, isRefetching } = useQuery(adminMeQuery);
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  const [actionsSlot, setActionsSlot] = useState<HTMLElement | null>(null);
  if (isPending) {
    return (
      <div className="grid gap-4 pt-8" aria-busy="true" aria-label="Loading admin">
        <Skeleton className="h-10 w-1/3 rounded-lg" />
        <div className="grid grid-cols-1 gap-5 lg:grid-cols-[minmax(10rem,14rem)_minmax(0,1fr)]">
          <Skeleton className="h-12 rounded-xl lg:h-64" />
          <Skeleton className="h-64 rounded-xl" />
        </div>
      </div>
    );
  }
  if (isError) {
    return (
      <>
        <PageHeader title="Admin" />
        <PageError error={error} what="check your admin access" onRetry={() => void refetch()} retrying={isRefetching} />
      </>
    );
  }
  if (!me) return <AdminForbidden />;
  const page = adminLinkFor(pathname);
  return (
    <AdminActionsContext value={actionsSlot}>
      <PageHeader title={page.title} subtitle={page.description} actions={<div ref={setActionsSlot} className="flex items-center gap-2" />} />
      <div className="grid grid-cols-1 items-start gap-x-8 gap-y-5 pb-10 lg:grid-cols-[minmax(10rem,14rem)_minmax(0,1fr)]">
        <AdminNav permissions={me.permissions} />
        <div className="min-w-0">
          <Outlet />
        </div>
      </div>
    </AdminActionsContext>
  );
}
