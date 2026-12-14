import { useState } from "react";
import { AnnouncementDetailView } from "./announcement-detail";
import { SentList } from "./sent-list";

/** Sent messages: the list on the left, the chosen one on the right. On a phone they stack, list first. With none chosen, the newest shows. */
export function SentSplit({ selectedId, onNew }: { selectedId: string | undefined; onNew: () => void }) {
  const [first, setFirst] = useState<string | undefined>();
  const shown = selectedId ?? first;
  return (
    <div className="grid grid-cols-1 items-start gap-4.5 lg:grid-cols-[minmax(18rem,2fr)_minmax(0,3fr)]">
      <SentList selectedId={selectedId} onFirst={setFirst} onNew={onNew} />
      {shown ? <AnnouncementDetailView key={shown} id={shown} /> : null}
    </div>
  );
}
