import { Badge } from "@/components/ui/badge";
import type { AnnouncementDetail } from "@trace/shared/admin-dashboard";
import { audienceLabel, linkLabel, peopleText } from "../utils/announcement";

const when = new Intl.DateTimeFormat("en-IN", { dateStyle: "medium", timeStyle: "short" });

/** What was sent and how: the words, the audience, the screen it opens, who sent it and when, and whether it was urgent. */
export function DetailMeta({ announcement: a }: { announcement: AnnouncementDetail["announcement"] }) {
  return (
    <div className="grid gap-4">
      <div className="min-w-0">
        <div className="flex flex-wrap items-center gap-2">
          <h2 className="min-w-0 break-words text-title3">{a.title}</h2>
          {a.urgent ? <Badge variant="accent">Urgent</Badge> : null}
        </div>
        <p className="mt-1 max-w-[60ch] break-words text-body-sm text-ink2">{a.body}</p>
      </div>
      <dl className="grid grid-cols-[repeat(auto-fit,minmax(min(100%,11rem),1fr))] gap-x-6 gap-y-3 text-footnote">
        <div>
          <dt className="text-ink2">Who</dt>
          <dd>
            {audienceLabel(a.audience)}, {peopleText(a.recipients)}
          </dd>
        </div>
        <div>
          <dt className="text-ink2">Opens</dt>
          <dd>{linkLabel(a.link)}</dd>
        </div>
        <div>
          <dt className="text-ink2">Sent by</dt>
          <dd className="break-words">{a.createdBy ? a.createdBy.name : "A removed admin"}</dd>
        </div>
        <div>
          <dt className="text-ink2">Sent</dt>
          <dd>
            <time dateTime={new Date(a.createdAt).toISOString()}>{when.format(a.createdAt)}</time>
          </dd>
        </div>
        <div>
          <dt className="text-ink2">Quiet hours</dt>
          <dd>{a.urgent ? "Ignored: sent at once" : "Respected"}</dd>
        </div>
      </dl>
    </div>
  );
}
