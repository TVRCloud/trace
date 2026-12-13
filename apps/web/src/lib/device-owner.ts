// Whose data this browser holds. Waiting saves and form drafts hold money
// data in plain localStorage, keyed by the user's id (issue #56 review). The
// session check says who is signed in: a different person, or nobody (the
// session ran out, signed out elsewhere), wipes them, so one account's data
// never stays for the next or outlives the session. Kept tiny on purpose: the
// session check runs on the landing page, so this must not pull in the outbox.

const OWNER_KEY = "trace.owner";
/** Every localStorage key that holds one person's data starts with one of these. */
export const USER_DATA_PREFIXES = ["trace.outbox.", "trace.draft.", "trace.lastAccount"] as const;
/** The IndexedDB database holding each person's non-extractable encryption key (secure-store.ts). */
export const SECURE_DB = "trace-secure";

let owner: string | null | undefined;
const listeners = new Set<() => void>();

function readOwner(): string | null {
  try {
    return localStorage.getItem(OWNER_KEY);
  } catch {
    // Storage blocked: nothing is stored, so nobody owns it.
    return null;
  }
}

/** The signed-in person this browser's stored data belongs to, or null. */
export function deviceOwner(): string | null {
  if (owner === undefined) owner = readOwner();
  return owner;
}

/** Calls `listener` when the owner changes (here or in another tab); returns the cleanup. */
export function onOwnerChange(listener: () => void): () => void {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

function emit() {
  for (const listener of listeners) listener();
}

/** The keys among `keys` that hold someone's data. */
export function userDataKeys(keys: string[]): string[] {
  return keys.filter((key) => USER_DATA_PREFIXES.some((prefix) => key.startsWith(prefix)));
}

/** Removes every waiting save and draft of every account from this browser, and the keys that encrypted them. */
export function wipeUserData() {
  try {
    for (const key of userDataKeys(Object.keys(localStorage))) localStorage.removeItem(key);
  } catch {
    // Storage blocked: there is nothing stored to wipe.
  }
  try {
    // Without its key, any ciphertext left behind can't be read.
    indexedDB.deleteDatabase(SECURE_DB);
  } catch {
    // No IndexedDB: no key was ever stored.
  }
}

/**
 * The session check answered: `userId` is signed in, or nobody (null).
 * Nobody, or a different person than the stored data's owner, wipes it all.
 */
export function claimDevice(userId: string | null) {
  if (userId !== null && userId === deviceOwner()) return;
  wipeUserData();
  owner = userId;
  try {
    if (userId === null) localStorage.removeItem(OWNER_KEY);
    else localStorage.setItem(OWNER_KEY, userId);
  } catch {
    // Storage blocked: the owner only lives in memory, and so does the data.
  }
  emit();
}

// Another tab signed in as someone else, or saw the session end.
if (typeof window !== "undefined") {
  window.addEventListener("storage", (e) => {
    if (e.key !== OWNER_KEY && e.key !== null) return;
    const next = readOwner();
    if (next === owner) return;
    owner = next;
    emit();
  });
}
