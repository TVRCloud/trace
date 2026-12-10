import { CircleAlert, CloudOff } from "lucide-react";
import type { ReactNode } from "react";
import { Button } from "@/components/ui/button";
import { ApiError, describeError, isStaleConflict } from "@/lib/api-error";

/**
 * Why a form's save didn't land, and what to do (issue #56, states.md 3):
 * - no connection or no reply after the retries: the values stay, and the
 *   save can wait for the connection ("Save when connection is back") or try
 *   again now. A timeout is "not confirmed", never "failed": the same id
 *   settles it either way.
 * - 409 CONFLICT: changed on another device; use the latest or keep yours.
 * - anything else: the plain message.
 * Field errors are shown at their fields, not here.
 */
export function SaveProblem({
  error,
  action,
  onQueue,
  onRetry,
  onUseLatest,
  onKeepMine,
  latest,
}: {
  error: unknown;
  /** What was being saved, as a verb phrase: "save the budget". */
  action: string;
  onQueue?: () => void;
  onRetry?: () => void;
  onUseLatest?: () => void;
  onKeepMine?: () => void;
  /** A short summary of the latest values, shown with the conflict. */
  latest?: ReactNode;
}) {
  if (!error) return null;

  if (error instanceof ApiError && error.network) {
    return (
      <div role="alert" className="flex flex-col gap-3 rounded-md bg-card2 p-3.5 text-body-sm text-ink">
        <p className="flex items-start gap-3">
          <CloudOff className="mt-0.5 size-5 shrink-0 text-ink2" aria-hidden="true" />
          {error.timeout
            ? "The connection is too slow to confirm this save. What you typed is kept."
            : "No connection right now. What you typed is kept."}
        </p>
        <div className="flex flex-col gap-2 sm:flex-row">
          {onQueue ? (
            <Button type="button" size="sm" className="flex-1" onClick={onQueue}>
              Save when connection is back
            </Button>
          ) : null}
          {onRetry ? (
            <Button type="button" size="sm" variant="secondary" className="flex-1" onClick={onRetry}>
              Try again
            </Button>
          ) : null}
        </div>
      </div>
    );
  }

  if (isStaleConflict(error)) {
    return (
      <div role="alert" className="flex flex-col gap-3 rounded-md bg-warning p-3.5 text-body-sm text-on-warning">
        <div className="flex items-start gap-3">
          <CircleAlert className="mt-0.5 size-5 shrink-0" aria-hidden="true" />
          <div className="flex flex-col gap-1">
            <p className="font-semibold">Changed on another device</p>
            {latest ? <div>{latest}</div> : <p>Someone saved a newer version while you were editing.</p>}
          </div>
        </div>
        <div className="flex flex-col gap-2 sm:flex-row">
          {onUseLatest ? (
            <Button type="button" size="sm" variant="secondary" className="flex-1" onClick={onUseLatest}>
              Use the latest
            </Button>
          ) : null}
          {onKeepMine ? (
            <Button type="button" size="sm" className="flex-1" onClick={onKeepMine}>
              Keep mine
            </Button>
          ) : null}
        </div>
      </div>
    );
  }

  return (
    <div role="alert" className="flex items-start gap-3 rounded-md bg-warning p-3.5 text-body-sm text-on-warning">
      <CircleAlert className="mt-0.5 size-5 shrink-0" aria-hidden="true" />
      <p>{describeError(error, action)}</p>
    </div>
  );
}
