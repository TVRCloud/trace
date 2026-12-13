import { useInfiniteQuery, useQuery } from "@tanstack/react-query";
import { Clock, Megaphone, MessageSquareOff, Users } from "lucide-react";
import { adminAuditQuery, adminMeQuery, announcementAudienceQuery, announcementsQuery, captureFormatsQuery } from "../api/admin-api";
import { canSendMessages } from "../utils/admin-links";
import { relativeTime } from "../utils/relative-time";
import { sentThisMonth, unmatchedTotals } from "../utils/stats";
import { AdminStatTile } from "./admin-stat-tile";

const NO_FILTERS = { reason: "", sender: "" } as const;
const SHAPES_LIMIT = 200;

/** People who get messages, this month's messages, unmatched shapes and the last change: each from its own endpoint, so one failing leaves the others. */
export function AdminOverviewStats() {
  const { data: me } = useQuery(adminMeQuery);
  const messaging = me ? canSendMessages(me.permissions) : false;
  const audience = useQuery({ ...announcementAudienceQuery, enabled: messaging });
  const sent = useInfiniteQuery({ ...announcementsQuery, enabled: messaging });
  const unmatched = useQuery(captureFormatsQuery(NO_FILTERS));
  const audit = useQuery(adminAuditQuery({ action: "config.change", actor: "" }, 1));

  const month = sent.data ? sentThisMonth(sent.data.pages[0]?.items ?? [], Date.now(), !!sent.data.pages[0]?.nextCursor) : null;
  const totals = unmatched.data ? unmatchedTotals(unmatched.data.formats) : null;
  const lastChange = audit.data?.entries[0];

  return (
    <div className="grid grid-cols-[repeat(auto-fit,minmax(min(100%,13rem),1fr))] gap-3">
      {messaging ? (
        <>
          <AdminStatTile
            icon={Users}
            label="People who get messages"
            value={audience.data ? audience.data.all.toLocaleString("en-IN") : ""}
            note="See everyone"
            to="/admin/users"
            loading={audience.isPending}
            failed={audience.isError}
            onRetry={() => void audience.refetch()}
          />
          <AdminStatTile
            icon={Megaphone}
            label="Messages sent this month"
            value={month ? `${month.count.toLocaleString("en-IN")}${month.atLeast ? "+" : ""}` : ""}
            note="Write a message"
            to="/admin/messages"
            loading={sent.isPending}
            failed={sent.isError}
            onRetry={() => void sent.refetch()}
          />
        </>
      ) : null}
      <AdminStatTile
        icon={MessageSquareOff}
        label="Unmatched message shapes"
        value={totals ? `${totals.shapes.toLocaleString("en-IN")}${totals.shapes >= SHAPES_LIMIT ? "+" : ""}` : ""}
        note={totals ? `${totals.messages.toLocaleString("en-IN")} ${totals.messages === 1 ? "message" : "messages"} the parsers couldn't read` : "See them"}
        to="/admin/unmatched"
        loading={unmatched.isPending}
        failed={unmatched.isError}
        onRetry={() => void unmatched.refetch()}
      />
      <AdminStatTile
        icon={Clock}
        label="Last control change"
        value={audit.data ? (lastChange ? relativeTime(lastChange.createdAt, Date.now()) : "None yet") : ""}
        note="Open activity"
        to="/admin/activity"
        loading={audit.isPending}
        failed={audit.isError}
        onRetry={() => void audit.refetch()}
      />
    </div>
  );
}
