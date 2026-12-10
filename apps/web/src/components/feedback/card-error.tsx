import { CircleAlert } from "lucide-react";
import { Button } from "@/components/ui/button";
import { canRetry, describeError } from "@/lib/api-error";
import { cn } from "@/lib/utils";

/**
 * One card or widget failed while the rest of the page loaded (states.md
 * section 3, smallest scope): what failed, in place, with Retry. Never a
 * zero or an empty list standing in for data that didn't arrive.
 */
export function CardError({
  error,
  what,
  onRetry,
  retrying = false,
  className,
}: {
  error: unknown;
  /** What didn't load, as a verb phrase: "load your recent payments". */
  what: string;
  onRetry?: () => void;
  retrying?: boolean;
  className?: string;
}) {
  return (
    <div role="alert" className={cn("flex flex-wrap items-center gap-x-3 gap-y-2 rounded-md bg-card2 p-3.5 text-body-sm text-ink", className)}>
      <CircleAlert className="size-5 shrink-0 text-ink2" aria-hidden="true" />
      <p className="min-w-0 flex-1">{describeError(error, what)}</p>
      {onRetry && canRetry(error) ? (
        <Button size="sm" variant="secondary" onClick={onRetry} disabled={retrying}>
          Retry
        </Button>
      ) : null}
    </div>
  );
}
