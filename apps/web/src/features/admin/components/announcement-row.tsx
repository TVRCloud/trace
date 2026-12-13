import { Badge } from "@/components/ui/badge";
import { TableCell, TableRow } from "@/components/ui/table";
import { type Announcement } from "../api/admin-api";
import { audienceLabel, firstLine, linkLabel, peopleText, readPercent, readShare } from "../utils/announcement";
import { relativeTime } from "../utils/relative-time";

const absolute = new Intl.DateTimeFormat("en-IN", { dateStyle: "medium", timeStyle: "short" });

/** One sent message: what it said, who got it, a bar for how many read it, who sent it and when. */
export function AnnouncementRow({ item, now }: { item: Announcement; now: number }) {
  const share = readShare(item.readCount, item.recipients);
  return (
    <TableRow>
      <TableCell className="max-w-[min(26rem,45vw)]">
        <p className="truncate text-subhead">{item.title}</p>
        <p className="truncate text-footnote text-ink2">{firstLine(item.body)}</p>
        <p className="truncate text-caption text-ink3">Opens {linkLabel(item.link)}</p>
      </TableCell>
      <TableCell className="hidden whitespace-nowrap md:table-cell">
        <Badge variant="outline">{audienceLabel(item.audience)}</Badge>
        <p className="mt-1 text-footnote text-ink2">{peopleText(item.recipients)}</p>
      </TableCell>
      <TableCell className="min-w-32">
        <p className="tabular text-footnote">
          {item.readCount.toLocaleString("en-IN")} of {item.recipients.toLocaleString("en-IN")}
          <span className="ml-1.5 text-ink2">{readPercent(item.readCount, item.recipients)}</span>
        </p>
        <div className="mt-1.5 h-1.5 overflow-hidden rounded-full bg-card2" aria-hidden="true">
          <div className="h-full rounded-full bg-ink2" style={{ width: `${share * 100}%` }} />
        </div>
      </TableCell>
      <TableCell className="hidden text-footnote text-ink2 lg:table-cell">{item.createdBy ? item.createdBy.name : "A removed admin"}</TableCell>
      <TableCell className="hidden whitespace-nowrap text-footnote text-ink2 sm:table-cell">
        <time dateTime={new Date(item.createdAt).toISOString()} title={absolute.format(item.createdAt)}>
          {relativeTime(item.createdAt, now)}
        </time>
      </TableCell>
    </TableRow>
  );
}
