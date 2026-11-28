import { useQuery } from "@tanstack/react-query";
import { Outlet } from "@tanstack/react-router";
import { PageHeader } from "@/components/layout/page-header";
import { Skeleton } from "@/components/ui/skeleton";
import { adminMeQuery } from "../api/admin-api";
import { AdminForbidden } from "./admin-forbidden";
import { AdminNav } from "./admin-nav";

/**
 * The admin area's frame (ADR 0021): asks the server who you are first and
 * shows nothing else until it answers. A non-admin gets the "no access" page;
 * the API refuses them on every route regardless.
 */
export function AdminLayout() {
  const { data: me, isPending, isError, refetch } = useQuery(adminMeQuery);
  if (isPending) {
    return (
      <div className="grid gap-4 pt-8" aria-busy="true" aria-label="Loading admin">
        <Skeleton className="h-10 w-48 rounded-lg" />
        <Skeleton className="h-40 rounded-xl" />
      </div>
    );
  }
  if (isError) {
    return (
      <section role="alert" className="py-12 text-center text-body-sm text-ink2">
        Couldn't check your access.{" "}
        <button type="button" className="font-semibold text-link underline-offset-4 hover:underline" onClick={() => void refetch()}>
          Try again
        </button>
      </section>
    );
  }
  if (!me) return <AdminForbidden />;
  return (
    <>
      <PageHeader title="Admin" subtitle="App-wide settings and the record of every change." />
      <div className="grid max-w-3xl gap-5">
        {/* On desktop the sidebar lists these; the tabs are for phone-sized windows. */}
        <div className="lg:hidden">
          <AdminNav />
        </div>
        <Outlet />
      </div>
    </>
  );
}
