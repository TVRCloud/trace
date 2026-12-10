import { useSyncExternalStore } from "react";
import { isReachable, subscribeConnection } from "@/lib/connection";

/**
 * Whether Trace can reach the API, live: the browser's online flag, corrected
 * by every request's outcome (states.md section 4: a failed request is the truth).
 */
export function useOnline(): boolean {
  return useSyncExternalStore(subscribeConnection, isReachable, () => true);
}
