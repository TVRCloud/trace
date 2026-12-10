import { useEffect, useRef, useState } from "react";
import { LOADING_DELAY_MS, LOADING_MIN_MS, nextLoadingState } from "@/utils/delayed-loading";

/**
 * No flicker (states.md section 2): an indicator appears only after the wait
 * passes 300 ms, and once shown stays at least 500 ms. The one shared hook.
 */
export function useDelayedLoading(loading: boolean, delayMs = LOADING_DELAY_MS, minMs = LOADING_MIN_MS): boolean {
  const [shown, setShown] = useState(false);
  const shownAt = useRef<number | null>(null);

  useEffect(() => {
    const step = nextLoadingState({ loading, shownAt: shownAt.current, now: Date.now(), delayMs, minMs });
    if (step.waitMs === null) return;
    const timer = setTimeout(() => {
      const show = step.show;
      shownAt.current = show ? Date.now() : null;
      setShown(show);
    }, step.waitMs);
    return () => clearTimeout(timer);
  }, [loading, delayMs, minMs]);

  return shown;
}
