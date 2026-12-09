import { useEffect } from "react";

/** Tells the frame around a form whether it has unsaved edits (and that it has none once the form goes away). */
export function useReportDirty(dirty: boolean, onDirtyChange?: (dirty: boolean) => void) {
  useEffect(() => {
    onDirtyChange?.(dirty);
    return () => onDirtyChange?.(false);
  }, [dirty, onDirtyChange]);
}
