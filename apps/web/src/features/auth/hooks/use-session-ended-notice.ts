import { useSyncExternalStore } from "react";
import { deviceOwner } from "@/lib/device-owner";
import { onVaultChange, vaultHasPrefix } from "@/lib/vault";

const MESSAGE = "Your session ended. Sign in again to send your waiting saves.";

function waitingSaves(): boolean {
  return deviceOwner() !== null && vaultHasPrefix("trace.outbox.");
}

/**
 * On the sign-in page: saves of the person whose session ran out are still
 * waiting in this browser (kept encrypted), so say so. Undefined when there are none.
 */
export function useSessionEndedNotice(): string | undefined {
  const waiting = useSyncExternalStore(onVaultChange, waitingSaves, () => false);
  return waiting ? MESSAGE : undefined;
}
