// Whose data this browser holds. Waiting saves and form drafts hold money
// data in plain localStorage, keyed by the user's id (issue #56 review). The
// session check says who is signed in: a different person, or nobody (the
// session ran out, signed out elsewhere), wipes them, so one account's data
// never stays for the next or outlives the session. Kept tiny on purpose: the
// session check runs on the landing page, so this must not pull in the outbox.

const OWNER_KEY = "trace.owner";
/** When the session ended on its own (ms); kept saves and drafts expire KEEP_MS after it. */
const ENDED_KEY = "trace.sessionEndedAt";
/** How long saves and drafts stay encrypted here after a session ended on its own (ADR 0032). */
export const KEEP_MS = 72 * 60 * 60 * 1000;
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

function readEndedAt(): number | null {
  try {
    const at = Number(localStorage.getItem(ENDED_KEY));
    return Number.isFinite(at) && at > 0 ? at : null;
  } catch {
    return null;
  }
}

/** True while the session has ended and the kept data waits for the same person to sign in; nothing is shown or restored then. */
export function sessionEnded(): boolean {
  return readEndedAt() !== null;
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
    localStorage.removeItem(ENDED_KEY);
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
  if (userId !== null && userId === deviceOwner()) {
    // The same person is back: the kept data is theirs again.
    try {
      if (readEndedAt() !== null) {
        localStorage.removeItem(ENDED_KEY);
      }
    } catch {
      // Storage blocked: nothing was kept.
    }
    return;
  }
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

/**
 * The session check found nobody. With saves or drafts kept for an owner, the end is stamped once; once
 * KEEP_MS has passed (checked at app start and every session check) everything is wiped, key included.
 * Nobody can tell a revoked session from a run-out one on the client (Better Auth answers null for both), so the
 * limit applies to both. `now` is injectable for tests.
 */
export function endDeviceSession(now: number = Date.now()) {
  if (deviceOwner() === null) {
    claimDevice(null);
    return;
  }
  const at = readEndedAt();
  if (at !== null && now - at >= KEEP_MS) {
    claimDevice(null);
    return;
  }
  if (at === null) {
    try {
      localStorage.setItem(ENDED_KEY, String(now));
    } catch {
      // Storage blocked: nothing is kept anyway.
    }
  }
}

// Another tab signed in as someone else, or saw the session end.
if (typeof window !== "undefined") {
  window.addEventListener("storage", (e) => {
    if (e.key !== OWNER_KEY && e.key !== ENDED_KEY && e.key !== null) return;
    const next = readOwner();
    if (next === owner) return;
    owner = next;
    emit();
  });
}
