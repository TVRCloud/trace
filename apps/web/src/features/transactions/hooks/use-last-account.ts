import { useCallback } from "react";

const KEY = "trace.lastAccount";

/** The account used last on this device (old app always picked the first one). Storage can fail; then there's no default. */
export function useLastAccount() {
  const read = useCallback((): string | null => {
    try {
      return localStorage.getItem(KEY);
    } catch {
      return null;
    }
  }, []);
  const write = useCallback((id: string) => {
    try {
      localStorage.setItem(KEY, id);
    } catch {
      // Private mode or blocked storage: the default just won't be remembered.
    }
  }, []);
  return { read, write };
}
