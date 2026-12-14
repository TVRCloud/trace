import { Radio } from "lucide-react";
import { useNow } from "../hooks/use-now";
import { lastPushText, timeText } from "../utils/delivery";

/** One live line: when a push last went out and that the sender runs every minute; when the next one is due, that too. Refreshes itself. */
export function QueueLiveLine({ lastPushAt, nextAt, fetching }: { lastPushAt: number | null; nextAt: number | null; fetching: boolean }) {
  const now = useNow();
  return (
    <p className="flex flex-wrap items-center gap-x-2 gap-y-1 text-footnote text-ink2" role="status">
      <Radio className={fetching ? "size-4 animate-pulse text-link motion-reduce:animate-none" : "size-4 text-ink3"} aria-hidden="true" />
      <span>
        {lastPushText(lastPushAt, now)}. The sender runs every minute.
        {nextAt ? ` Next goes out ${timeText(nextAt, now)}.` : ""}
      </span>
    </p>
  );
}
