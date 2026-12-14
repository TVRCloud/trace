import { CloudOff, TriangleAlert } from "lucide-react";
import { Card } from "@/components/layout/card";
import { Button } from "@/components/ui/button";
import { ApiError, canRetry, describeError } from "@/lib/api-error";
import { IconTile } from "./icon-tile";
import { ErrorReference } from "./error-reference";

/**
 * The page's data didn't load (states.md section 3): the shell stays, this
 * takes the content area. Says what happened in plain words, offers Retry when
 * it can help, and shows the API's request id as the reference.
 */
export function PageError({ error, what, onRetry, retrying = false }: { error: unknown; what: string; onRetry?: () => void; retrying?: boolean }) {
  const offline = error instanceof ApiError && error.network;
  const reference = error instanceof ApiError ? error.requestId : null;
  const Icon = offline ? CloudOff : TriangleAlert;
  return (
    <Card role="alert" padding="none" className="flex flex-col items-center gap-2 px-6 py-[clamp(2rem,6vw,3.5rem)] text-center">
      <IconTile icon={Icon} />
      <p className="max-w-[44ch] text-body text-ink">{describeError(error, what)}</p>
      {onRetry && canRetry(error) ? (
        <Button className="mt-2" variant="secondary" onClick={onRetry} disabled={retrying}>
          Retry
        </Button>
      ) : null}
      {reference ? <ErrorReference reference={reference} className="mt-1" /> : null}
    </Card>
  );
}
