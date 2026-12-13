import { UserAvatar } from "@/components/brand/user-avatar";
import { type Announcement } from "../api/admin-api";
import { audienceLabel, firstLine, linkLabel, peopleText } from "../utils/announcement";
import { relativeTime } from "../utils/relative-time";

const absolute = new Intl.DateTimeFormat("en-IN", { dateStyle: "medium", timeStyle: "short" });

/** One sent message: what it said, to whom, how many read it, when and by whom. */
export function AnnouncementRow({ item, now }: { item: Announcement; now: number }) {
  return (
    <li className="grid gap-1 py-3">
      <div className="flex items-baseline justify-between gap-3">
        <p className="min-w-0 truncate text-subhead font-semibold">{item.title}</p>
        <time dateTime={new Date(item.createdAt).toISOString()} title={absolute.format(item.createdAt)} className="shrink-0 text-caption text-ink2">
          {relativeTime(item.createdAt, now)}
        </time>
      </div>
      <p className="truncate text-footnote text-ink2">{firstLine(item.body)}</p>
      <p className="flex flex-wrap items-center gap-x-2 gap-y-0.5 text-caption text-ink2">
        <span>
          {audienceLabel(item.audience)} · {peopleText(item.recipients)}
        </span>
        <span aria-hidden="true">·</span>
        <span className="tabular">Read by {item.readCount.toLocaleString("en-IN")}</span>
        <span aria-hidden="true">·</span>
        <span>Opens {linkLabel(item.link)}</span>
      </p>
      <p className="flex items-center gap-2 text-caption text-ink2">
        <UserAvatar name={item.createdBy?.name ?? "?"} className="size-5 text-caption2" />
        <span className="truncate">Sent by {item.createdBy ? item.createdBy.name : "a removed admin"}</span>
      </p>
    </li>
  );
}
