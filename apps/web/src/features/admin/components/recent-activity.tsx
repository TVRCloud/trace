import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { History } from "lucide-react";
import { CardError } from "@/components/feedback/card-error";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { adminAuditQuery } from "../api/admin-api";
import { auditSummary, auditTitle } from "../utils/audit-entries";
import { relativeTime } from "../utils/relative-time";
import { AdminCard } from "./admin-card";

const RECENT = 8;

/** The latest few log entries, one line each, with a link to the full record. */
export function RecentActivity() {
  const { data, isPending, isError, error, refetch, isRefetching } = useQuery(adminAuditQuery());
  const now = Date.now();
  return (
    <AdminCard aria-labelledby="recent-activity" className="flex h-full flex-col">
      <div className="flex items-center justify-between gap-3 px-5 pt-5 pb-3">
        <h2 id="recent-activity" className="text-headline">
          Recent activity
        </h2>
        <Link to="/admin/activity" className="rounded-sm text-footnote font-semibold text-link underline-offset-4 outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
          See all
        </Link>
      </div>
      {isPending ? (
        <SkeletonRows count={6} label="Loading recent activity" />
      ) : isError || !data ? (
        <CardError error={error} what="load recent activity" onRetry={() => void refetch()} retrying={isRefetching} className="m-5 mt-1" />
      ) : data.entries.length === 0 ? (
        <p className="flex items-center gap-2 px-5 pt-1 pb-5 text-body-sm text-ink2">
          <History className="size-4" aria-hidden="true" /> Nothing yet. Changes and sent messages appear here.
        </p>
      ) : (
        <ul className="flex-1 divide-y divide-line2 border-t border-line2">
          {data.entries.slice(0, RECENT).map((e) => (
            <li key={e.id} className="flex items-baseline justify-between gap-4 px-5 py-3">
              <div className="min-w-0">
                <p className="truncate text-body-sm">{auditTitle(e)}</p>
                <p className="truncate text-footnote text-ink2">
                  {e.actor?.name ?? "Unknown"}
                  {auditSummary(e) ? `: ${auditSummary(e)}` : ""}
                </p>
              </div>
              <time dateTime={new Date(e.createdAt).toISOString()} className="shrink-0 text-footnote text-ink2">
                {relativeTime(e.createdAt, now)}
              </time>
            </li>
          ))}
        </ul>
      )}
    </AdminCard>
  );
}
