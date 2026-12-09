import { useEffect, useState } from "react";

export type UnsavedGate = ReturnType<typeof useUnsavedGate>;

/**
 * Leaving a form with unsaved edits asks first. The form reports its state with `setUnsaved`; anything that would leave
 * it (the close button, Escape, a click outside, opening another item) goes through `ask(action)`: it runs at once
 * when nothing is unsaved, otherwise it waits (`confirming`) for `discard` (run it) or `keep` (drop it).
 */
export function useUnsavedGate(open = true) {
  const [unsaved, setUnsaved] = useState(false);
  const [pending, setPending] = useState<(() => void) | null>(null);
  // A frame that stays mounted while closed must not carry the question or the flag over to the next time it opens.
  useEffect(() => {
    if (!open) {
      setPending(null);
      setUnsaved(false);
    }
  }, [open]);
  return {
    unsaved,
    setUnsaved,
    confirming: pending !== null,
    ask: (action: () => void) => (unsaved ? setPending(() => action) : action()),
    keep: () => setPending(null),
    discard: () => {
      const action = pending;
      setPending(null);
      setUnsaved(false);
      action?.();
    },
  };
}
