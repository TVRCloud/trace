import { useCallback } from "react";
import { deviceOwner } from "@/lib/device-owner";

// One key per signed-in person ("trace.lastAccount.<userId>"); the sign-out wipe
// removes it (device-owner.ts), so it never carries over to the next person.
const key = () => {
  const owner = deviceOwner();
  return owner ? `trace.lastAccount.${owner}` : null;
};

/** The account this person used last on this device (old app always picked the first one). Storage can fail, or nobody may be signed in; then there's no default. */
export function useLastAccount() {
  const read = useCallback((): string | null => {
    try {
      const k = key();
      return k ? localStorage.getItem(k) : null;
    } catch {
      return null;
    }
  }, []);
  const write = useCallback((id: string) => {
    try {
      const k = key();
      if (k) localStorage.setItem(k, id);
    } catch {
      // Private mode or blocked storage: the default just won't be remembered.
    }
  }, []);
  return { read, write };
}
