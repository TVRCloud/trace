import { useInfiniteQuery } from "@tanstack/react-query";
import { useState } from "react";
import { announcementsQuery } from "../api/admin-api";
import { AnnouncementDetailView } from "./announcement-detail";
import { SentList } from "./sent-list";

/** Sent messages: the list on the left, the chosen one on the right. On a phone they stack, list first. With none chosen, the newest shows. With nothing sent, the empty state takes the whole width. */
export function SentSplit({ selectedId, onNew }: { selectedId: string | undefined; onNew: () => void }) {
  const [first, setFirst] = useState<string | undefined>();
  const { isSuccess, data } = useInfiniteQuery(announcementsQuery);
  const empty = isSuccess && data.pages.every((p) => p.items.length === 0);
  const shown = selectedId ?? first;
  return (
    <div className={empty ? "grid" : "grid grid-cols-1 items-start gap-4.5 lg:grid-cols-[minmax(18rem,2fr)_minmax(0,3fr)]"}>
      <SentList selectedId={selectedId} onFirst={setFirst} onNew={onNew} />
      {shown ? <AnnouncementDetailView key={shown} id={shown} /> : null}
    </div>
  );
}
