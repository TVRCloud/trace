// Open forms keep a draft in this browser so a reload or a crash loses
// nothing typed (issue #56). Storage can be blocked or full, so every call is
// guarded and a missing draft is normal. Sign-out clears them all.

const PREFIX = "trace.draft.";

export function readDraft<T>(key: string): T | null {
  try {
    const raw = localStorage.getItem(PREFIX + key);
    return raw ? (JSON.parse(raw) as T) : null;
  } catch {
    // Blocked storage or a damaged draft: start from the form's own values.
    return null;
  }
}

export function writeDraft(key: string, values: unknown) {
  try {
    localStorage.setItem(PREFIX + key, JSON.stringify(values));
  } catch {
    // Storage full or blocked: the form still works, only without a draft.
  }
}

export function clearDraft(key: string) {
  try {
    localStorage.removeItem(PREFIX + key);
  } catch {
    // Nothing to clear when storage is blocked.
  }
}

/** Removes every draft (sign-out: nothing of one account stays for the next). */
export function clearAllDrafts() {
  try {
    for (const key of Object.keys(localStorage)) if (key.startsWith(PREFIX)) localStorage.removeItem(key);
  } catch {
    // Storage blocked: there are no drafts to clear.
  }
}
