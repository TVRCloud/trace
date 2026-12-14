import { Info } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import type { useSendPreview } from "../hooks/use-send-preview";
import { previewSentences } from "../utils/delivery";

/** "What will happen", in plain sentences, from the server's preview of this exact send. */
export function SendSummary({ state, urgent, chosen }: { state: ReturnType<typeof useSendPreview>; urgent: boolean; chosen: boolean }) {
  return (
    <section aria-labelledby="what-happens" className="grid gap-2 rounded-lg bg-card2 p-4">
      <h3 id="what-happens" className="text-headline">
        What will happen
      </h3>
      <div aria-live="polite" className={state.stale && state.preview ? "opacity-60 transition-opacity" : "transition-opacity"}>
        {!chosen ? (
          <p className="flex gap-2 text-footnote text-ink2">
            <Info className="mt-0.5 size-4 shrink-0" aria-hidden="true" /> Choose who gets it to see what will happen.
          </p>
        ) : state.failed ? (
          <div role="alert" className="flex flex-wrap items-center gap-x-3 gap-y-2 text-footnote text-ink2">
            <p className="min-w-0 flex-1">Couldn't work out what will happen. You can still send.</p>
            <Button type="button" size="sm" variant="secondary" onClick={state.refetch}>
              Retry
            </Button>
          </div>
        ) : state.pending || !state.preview ? (
          <div className="grid gap-2" role="status" aria-label="Working out what will happen">
            <Skeleton className="h-4 w-4/5" />
            <Skeleton className="h-4 w-3/5" />
          </div>
        ) : (
          <ul className="grid gap-2 text-body-sm">
            {previewSentences(state.preview, urgent).map((line) => (
              <li key={line} className="flex gap-2">
                <span className="mt-2 size-1.5 shrink-0 rounded-full bg-ink3" aria-hidden="true" />
                {line}
              </li>
            ))}
          </ul>
        )}
      </div>
    </section>
  );
}
