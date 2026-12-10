import { useElapsed } from "@/hooks/use-elapsed";
import { SLOW_SAVE_MS } from "@/lib/retry";

/**
 * "Weak connection, still saving…" once a save has run 3 s (issue #56): the
 * save is still trying (with the same id), so this is no error. Polite status.
 */
export function PendingHint({ pending }: { pending: boolean }) {
  const slow = useElapsed(pending, SLOW_SAVE_MS);
  // The live region stays mounted (sr-only while quiet) so the hint is announced when it appears.
  return (
    <p role="status" className={pending && slow ? "text-center text-footnote text-ink2" : "sr-only"}>
      {pending && slow ? "Weak connection, still saving…" : null}
    </p>
  );
}
