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

/**
 * The admin console's frame (ADR 0021): asks the server who you are first and shows nothing else until it answers. A
 * non-admin gets the "no access" page; the API refuses them on every route regardless. Then a header (the page's title,
 * one line on what it is for, its main action top right) over the page. The admin pages are in the main sidebar's Admin
 * group (admins only); the console has no menu of its own.
 */
export function AdminLayout() {
  const { data: me, isPending, isError, error, refetch, isRefetching } = useQuery(adminMeQuery);
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  const [actionsSlot, setActionsSlot] = useState<HTMLElement | null>(null);
  if (isPending) {
    return (
      <div className="grid gap-4.5 pt-8" aria-busy="true" aria-label="Loading admin">
        <Skeleton className="h-10 w-1/3 rounded-lg" />
        <Skeleton className="h-64 rounded-lg" />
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
      <PageHeader eyebrow="Admin" title={page.title} subtitle={page.description} actions={<div ref={setActionsSlot} className="flex flex-wrap items-center gap-2" />} />
      <div className="min-w-0 pb-10">
        <Outlet />
      </div>
    </AdminActionsContext>
  );
}
