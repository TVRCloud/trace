import { useOnline } from "./use-online";

/**
 * Whether actions that must reach the API now can run (deletes, bulk actions:
 * never queued, states.md section 4). `reason` goes next to the disabled
 * control. Saves don't use this: they offer "Save when connection is back".
 */
export function useCanWrite(action = "make this change"): { canWrite: boolean; reason: string | undefined } {
  const online = useOnline();
  return { canWrite: online, reason: online ? undefined : `Connect to the internet to ${action}.` };
}
