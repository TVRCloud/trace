import type { ErrorComponentProps } from "@tanstack/react-router";
import { useRouter } from "@tanstack/react-router";
import { TriangleAlert } from "lucide-react";
import { useEffect, useRef } from "react";
import { Button } from "@/components/ui/button";
import { reporter } from "@/lib/telemetry/reporter";

/**
 * Shown when a page crashes or its data fails to load (router-level error
 * boundary). Reports the error once, says what happened in plain words, and
 * offers a retry and a way home. The reference id lets support find the report.
 */
export function RouteError({ error, reset }: ErrorComponentProps) {
  const router = useRouter();
  const reference = useRef(crypto.randomUUID().slice(0, 8));
  useEffect(() => {
    reporter.captureError(error, { route: window.location.pathname, tags: { reference: reference.current, boundary: "route" } });
  }, [error]);

  return (
    <section role="alert" className="mx-auto flex max-w-[40ch] flex-col items-center gap-3 px-6 py-[clamp(3rem,10vh,6rem)] text-center">
      <span className="grid size-14 place-items-center rounded-full bg-card2 text-link" aria-hidden="true">
        <TriangleAlert className="size-6" />
      </span>
      <h1 className="text-title2">This page didn't load</h1>
      <p className="text-body-sm text-ink2">
        Something went wrong on our side, not yours. Your data is safe. Try again, and if it keeps happening, tell us reference{" "}
        <span className="font-mono text-ink">{reference.current}</span>.
      </p>
      <div className="mt-2 flex flex-wrap justify-center gap-2">
        <Button
          size="lg"
          onClick={() => {
            reset();
            void router.invalidate();
          }}
        >
          Try again
        </Button>
        <Button size="lg" variant="secondary" onClick={() => void router.navigate({ to: "/" })}>
          Go home
        </Button>
      </div>
    </section>
  );
}
