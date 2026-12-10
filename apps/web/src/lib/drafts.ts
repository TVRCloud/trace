import { deviceOwner } from "./device-owner";

// Open forms keep a draft in this browser so a reload or a crash loses
// nothing typed (issue #56). Storage can be blocked or full, so every call is
// guarded and a missing draft is normal. Drafts are kept per person
// ("trace.draft.<userId>.<form>") and only while someone is signed in:
// sign-out, a session that ran out and another person signing in clear them
// (device-owner.ts).

const PREFIX = "trace.draft.";

/** The storage key of a form's draft for the signed-in person; null when nobody is. */
export function draftKey(owner: string | null, key: string): string | null {
  return owner ? `${PREFIX}${owner}.${key}` : null;
}

export function readDraft<T>(key: string): T | null {
  const stored = draftKey(deviceOwner(), key);
  if (!stored) return null;
  try {
    const raw = localStorage.getItem(stored);
    return raw ? (JSON.parse(raw) as T) : null;
  } catch {
    // Blocked storage or a damaged draft: start from the form's own values.
    return null;
  }
}

export function writeDraft(key: string, values: unknown) {
  const stored = draftKey(deviceOwner(), key);
  // Nobody signed in: nothing typed is kept in storage.
  if (!stored) return;
  try {
    localStorage.setItem(stored, JSON.stringify(values));
  } catch {
    // Storage full or blocked: the form still works, only without a draft.
  }
}

export function clearDraft(key: string) {
  const stored = draftKey(deviceOwner(), key);
  if (!stored) return;
  try {
    localStorage.removeItem(stored);
  } catch {
    // Nothing to clear when storage is blocked.
  }
}

/** Removes every draft of every account (sign-out, account deleted: nothing of one account stays for the next). */
export function clearAllDrafts() {
  try {
    for (const key of Object.keys(localStorage)) if (key.startsWith(PREFIX)) localStorage.removeItem(key);
  } catch {
    // Storage blocked: there are no drafts to clear.
  }
}
