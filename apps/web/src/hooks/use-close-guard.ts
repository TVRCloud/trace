import { useState } from "react";

/**
 * Closing something with unsaved edits asks first. `request` is what the close button, Escape and a click outside call:
 * it closes at once when nothing is unsaved, otherwise it shows the question (`confirming`).
 */
export function useCloseGuard(unsaved: boolean, onClose: () => void) {
  const [confirming, setConfirming] = useState(false);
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
