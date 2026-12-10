import { useEffect, useState } from "react";
import { clearDraft, readDraft, writeDraft } from "@/lib/drafts";

/**
 * Keeps an open form's values in a draft while it has unsaved edits, so a
 * reload or a closed tab doesn't lose them (issue #56). Closing the form
 * (saved or discarded) removes the draft; a reload never runs that cleanup, so
 * the draft is there the next time the form opens.
 *
 * Returns the draft found when the form opened (use it as the initial values)
 * and `discardDraft` for the "Start over" action.
 */
export function useFormDraft<T>(key: string, values: T, dirty: boolean): { restored: T | null; discardDraft: () => void } {
  const [restored, setRestored] = useState<T | null>(() => readDraft<T>(key));
  const json = JSON.stringify(values);

  useEffect(() => {
    const timer = setTimeout(() => (dirty ? writeDraft(key, JSON.parse(json)) : clearDraft(key)), 300);
    return () => clearTimeout(timer);
  }, [key, json, dirty]);

  useEffect(() => () => clearDraft(key), [key]);

  return {
    restored,
    discardDraft: () => {
      clearDraft(key);
      setRestored(null);
    },
  };
}
