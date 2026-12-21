import { useSyncExternalStore } from "react";
import { claimDevice, deviceOwner, sessionEnded } from "@/lib/device-owner";
import { clearAllDrafts } from "@/lib/drafts";
import { clearOutbox } from "@/lib/outbox";
import { onVaultChange, vaultHasPrefix } from "@/lib/vault";

// Count only: no amount, payee or note is shown to whoever holds the device before the owner signs in again.
const MESSAGE = "Your session ended. Sign in again to send your waiting entries.";

function waitingSaves(): boolean {
  return deviceOwner() !== null && vaultHasPrefix("trace.outbox.");
}

/**
 * On the sign-in page: saves of the person whose session ran out are still
 * waiting in this browser (kept encrypted, for 72 hours), so say so. Undefined when there are none.
 */
export function useSessionEndedNotice(): string | undefined {
  const waiting = useSyncExternalStore(onVaultChange, waitingSaves, () => false);
  return waiting && sessionEnded() ? MESSAGE : undefined;
}

/** Wipes every waiting save, draft and the key that encrypted them, for anyone at the device. */
export function forgetWaitingSaves() {
  clearOutbox();
  clearAllDrafts();
  claimDevice(null);
}
