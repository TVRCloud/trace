import type { ErrorComponentProps } from "@tanstack/react-router";
import { useRouter } from "@tanstack/react-router";
import { TriangleAlert } from "lucide-react";
import { useEffect, useRef } from "react";
import { Button } from "@/components/ui/button";
import { ApiError, isUnexpected } from "@/lib/api-error";
import { reporter } from "@/lib/telemetry/reporter";
import { isChunkLoadError } from "@/utils/chunk-error";
import { ErrorReference } from "./error-reference";

const RELOADED_KEY = "trace.chunk-reload";

/** A new deploy removed the old code files: reload once to get the new ones. False when it already did (no loop). */
function reloadOnce(): boolean {
  try {
    if (sessionStorage.getItem(RELOADED_KEY)) return false;
    sessionStorage.setItem(RELOADED_KEY, "1");
  } catch {
    // Without storage there is no loop guard, so don't reload automatically.
    return false;
  }
  window.location.reload();
  return true;
}

/**
 * Shown when a page crashes or its data fails to load (router-level error
 * boundary). Reports unexpected errors once, says what happened in plain
 * words, and offers a retry and a way home. Focus moves to the heading; the
 * reference (request id or report id) can be copied for support.
 */
export function RouteError({ error, reset }: ErrorComponentProps) {
  const router = useRouter();
  const heading = useRef<HTMLHeadingElement>(null);
  const reference = useRef(error instanceof ApiError && error.requestId ? error.requestId : crypto.randomUUID().slice(0, 8));
  const chunk = isChunkLoadError(error);

  useEffect(() => {
    if (chunk && reloadOnce()) return;
    heading.current?.focus();
    if (isUnexpected(error)) reporter.captureError(error, { route: window.location.pathname, tags: { reference: reference.current, boundary: "route" } });
  }, [error, chunk]);

  return (
    <section role="alert" className="mx-auto flex max-w-[44ch] flex-col items-center gap-3 px-6 py-[clamp(3rem,10vh,6rem)] text-center">
      <span className="grid size-14 place-items-center rounded-full bg-card2 text-ink2" aria-hidden="true">
        <TriangleAlert className="size-6" />
      </span>
      <h1 ref={heading} tabIndex={-1} className="text-title2 outline-none">
        {chunk ? "Trace was updated" : "This page didn't load"}
      </h1>
      <p className="text-body-sm text-ink2">
        {chunk
          ? "A new version is out. Reload to get it. Your data is safe."
          : "Something went wrong on our side, not yours. Your data is safe. Try again, and if it keeps happening, send us the reference."}
      </p>
      <div className="mt-2 flex flex-wrap justify-center gap-2">
        <Button
          size="lg"
          onClick={() => {
            if (chunk) return window.location.reload();
            reset();
            void router.invalidate();
          }}
        >
          {chunk ? "Reload" : "Try again"}
        </Button>
        <Button size="lg" variant="secondary" onClick={() => void router.navigate({ to: "/" })}>
          Go home
        </Button>
      </div>
      {chunk ? null : <ErrorReference reference={reference.current} />}
    </section>
  );
}
