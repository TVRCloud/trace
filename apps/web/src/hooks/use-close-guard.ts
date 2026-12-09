import { useEffect, useState } from "react";

/**
 * Closing something with unsaved edits asks first. `request` is what the close button, Escape and a click outside call:
 * it closes at once when nothing is unsaved, otherwise it shows the question (`confirming`).
 */
export function useCloseGuard(unsaved: boolean, onClose: () => void, open = true) {
  const [confirming, setConfirming] = useState(false);
  // A frame that stays mounted while closed must not carry the question over to the next time it opens.
  useEffect(() => {
    if (!open) setConfirming(false);
  }, [open]);
  return {
    confirming,
    request: () => (unsaved ? setConfirming(true) : onClose()),
    keep: () => setConfirming(false),
    discard: () => {
      setConfirming(false);
      onClose();
    },
  };
}
