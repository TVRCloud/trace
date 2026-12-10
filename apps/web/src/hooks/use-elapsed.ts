import { useEffect, useState } from "react";

/** True once `active` has stayed true for `afterMs` (slow-load and slow-save hints); false again when it ends. */
export function useElapsed(active: boolean, afterMs: number): boolean {
  const [passed, setPassed] = useState(false);
  useEffect(() => {
    if (!active) {
      setPassed(false);
      return;
    }
    const timer = setTimeout(() => setPassed(true), afterMs);
    return () => clearTimeout(timer);
  }, [active, afterMs]);
  return passed;
}
