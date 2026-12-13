import { useSyncExternalStore } from "react";
import { deviceOwner, sessionEnded } from "./device-owner";
import { onVaultChange, startVault, vaultDelete, vaultGet, vaultKeys, vaultReady, vaultSet } from "./vault";

// Open forms keep a draft in this browser so a reload or a crash loses
// nothing typed (issue #56). Drafts are kept per person
// ("trace.draft.<userId>.<form>"), encrypted at rest (vault.ts), and only while
// someone is signed in: sign-out, a session that ran out and another person
// signing in clear them (device-owner.ts). Where the browser can't encrypt, a
// draft lives in memory only. A missing draft is normal.

const PREFIX = "trace.draft.";

/** The storage key of a form's draft for the signed-in person; null when nobody is. */
export function draftKey(owner: string | null, key: string): string | null {
  return owner ? `${PREFIX}${owner}.${key}` : null;
}

export function readDraft<T>(key: string): T | null {
  // A session that ended: kept drafts stay sealed until the same person signs in again.
  const stored = sessionEnded() ? null : draftKey(deviceOwner(), key);
  return stored ? vaultGet<T>(stored) : null;
}

export function writeDraft(key: string, values: unknown) {
  const stored = draftKey(deviceOwner(), key);
  // Nobody signed in: nothing typed is kept.
  if (stored) vaultSet(stored, values);
}

export function clearDraft(key: string) {
  const stored = draftKey(deviceOwner(), key);
  if (!stored) return;
  if (!vaultReady()) {
    // Stored drafts aren't loaded yet, so "no draft" proves nothing: remove it once they are.
    void startVault().then(() => {
      if (draftKey(deviceOwner(), key) === stored && vaultGet(stored) !== null) vaultDelete(stored);
    });
    return;
  }
  if (vaultGet(stored) !== null) vaultDelete(stored);
}

/** Removes every draft of every account (sign-out, account deleted: nothing of one account stays for the next). */
export function clearAllDrafts() {
  for (const key of vaultKeys(PREFIX)) vaultDelete(key);
  try {
    for (const key of Object.keys(localStorage)) if (key.startsWith(PREFIX)) localStorage.removeItem(key);
  } catch {
    // Storage blocked: there are no drafts to clear.
  }
}

/** Whether the signed-in person has a draft for this form, live (for the "Unsent draft" prompt). Waits for the stored drafts to load, so it can turn true a moment after load. */
export function useHasDraft(key: string): boolean {
  return useSyncExternalStore(
    onVaultChange,
    () => readDraft(key) !== null,
    () => false,
  );
}
