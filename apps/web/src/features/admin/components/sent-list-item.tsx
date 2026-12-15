import { Link } from "@tanstack/react-router";
import type { Announcement } from "../api/admin-api";
import { audienceLabel, peopleText } from "../utils/announcement";
import { statusLabel } from "../utils/delivery";
import { relativeTime } from "../utils/relative-time";
import { cn } from "@/lib/utils";
import { StatusPill } from "./status-pill";

/** One sent message in the list: title, who and when, and its status. The current one is marked and carries aria-current. */
export function SentListItem({ item, selected, now }: { item: Announcement; selected: boolean; now: number }) {
  const status = statusLabel(item.status);
  return (
    <li>
      <Link
        to="/admin/messages"
        search={{ id: item.id }}
        aria-current={selected ? "true" : undefined}
        className={cn("grid gap-1.5 px-4 py-3 outline-none transition-colors hover:bg-card2/60 focus-visible:ring-3 focus-visible:ring-inset focus-visible:ring-ring/40", selected && "bg-card2")}
      >
        <span className="flex items-baseline justify-between gap-3">
          <span className="min-w-0 truncate text-subhead">{item.title}</span>
          <time dateTime={new Date(item.createdAt).toISOString()} className="shrink-0 text-footnote text-ink2">
            {relativeTime(item.createdAt, now)}
          </time>
        </span>
        <span className="flex flex-wrap items-center justify-between gap-x-3 gap-y-1">
          <span className="text-footnote text-ink2">
            {audienceLabel(item.audience)}, {peopleText(item.recipients)}
            {item.urgent ? ", urgent" : ""}
          </span>
          <StatusPill {...status} />
        </span>
      </Link>
    </li>
  );
}
