import { deviceOwner, onOwnerChange } from "./device-owner";
import { encryptText, forgetKeys, isEncrypted, openText } from "./secure-store";

// What this browser keeps of the signed-in person's data (waiting saves, form
// drafts), encrypted at rest (secure-store.ts). Reads are synchronous from
// memory so forms and lists stay simple; writes encrypt and store in the
// background. Memory is filled once after load (`hydrate`), because decrypting
// is asynchronous. When the browser can't encrypt, data stays in memory only
// and is gone on reload: never stored as plain text.
//
// A stored value is "enc1:<iv>:<ciphertext>". An old plain JSON value from an
// earlier version is adopted once and rewritten encrypted (or dropped when this
// browser can't encrypt).

const memory = new Map<string, unknown>();
const listeners = new Set<() => void>();
let epoch = 0;
let ready = false;
let started: Promise<void> | null = null;
let writes: Promise<void> = Promise.resolve();
// Keys whose stored value couldn't be opened this start (key store failed): the stored text is kept as it is, so nothing is written over or removed for them; tried again next start.
const held = new Set<string>();
// How a key's value found in storage joins what memory already holds for it (written before the load finished). Default: memory wins.
const mergers: { prefix: string; merge: (stored: unknown, current: unknown) => unknown }[] = [];

/** Registers how stored data under `prefix` is joined with what was written before the load finished. */
export function setVaultMerge(prefix: string, merge: (stored: unknown, current: unknown) => unknown) {
  mergers.push({ prefix, merge });
}

function emit() {
  for (const listener of listeners) listener();
}

/** Calls `listener` when stored data was loaded, changed in another tab or written here; returns the cleanup. */
export function onVaultChange(listener: () => void): () => void {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

/** Whether what was stored has been decrypted into memory yet (false right after load). */
export function vaultReady(): boolean {
  return ready;
}

/** The value kept under `key` (a localStorage key of the signed-in person), or null. */
export function vaultGet<T>(key: string): T | null {
  return (memory.get(key) as T | undefined) ?? null;
}

/** Whether a stored key exists under this prefix right now. */
export function vaultHasPrefix(prefix: string): boolean {
  for (const key of memory.keys()) if (key.startsWith(prefix)) return true;
  return false;
}

/** Keys under this prefix. */
export function vaultKeys(prefix: string): string[] {
  return [...memory.keys()].filter((key) => key.startsWith(prefix));
}

/** Keeps `value` under `key`: at once in memory, then encrypted into localStorage. */
export function vaultSet(key: string, value: unknown, notify = true) {
  memory.set(key, value);
  const owner = deviceOwner();
  if (owner) {
    const mine = epoch;
    // Nothing is written before what is stored has been loaded and joined with this value (the load would otherwise be overwritten).
    const loaded = (started ?? Promise.resolve()).catch(() => undefined);
    writes = writes.then(() => loaded).then(() => store(owner, key, value, mine)).catch(() => undefined);
  }
  if (notify) emit();
}

/** Removes `key` from memory and storage. */
export function vaultDelete(key: string, notify = true) {
  memory.delete(key);
  // The stored value couldn't be opened: it may be fine, so it stays for the next start.
  if (held.has(key)) {
    if (notify) emit();
    return;
  }
  try {
    localStorage.removeItem(key);
  } catch {
    // Storage blocked: nothing to remove.
  }
  if (notify) emit();
}

async function store(owner: string, key: string, value: unknown, at: number) {
  // Someone else signed in, or the value changed again meanwhile: this write is stale.
  if (at !== epoch || owner !== deviceOwner() || memory.get(key) !== value || held.has(key)) return;
  const sealed = await encryptText(owner, key, JSON.stringify(value));
  if (!sealed || at !== epoch || memory.get(key) !== value || held.has(key)) return;
  try {
    localStorage.setItem(key, sealed);
  } catch {
    // Storage full or blocked: the value still lives in memory for this tab.
  }
}

/** The value, "lost" when it can never be read (key lost, text changed, damaged), or "unavailable" when the key store failed and it may be readable later. */
async function readStored(owner: string, key: string, raw: string): Promise<{ value: unknown } | "lost" | "unavailable"> {
  try {
    if (isEncrypted(raw)) {
      const opened = await openText(owner, key, raw);
      if (opened.status === "unavailable") return "unavailable";
      if (opened.status === "lost") return "lost";
      return { value: JSON.parse(opened.text) };
    }
    // Plain text from an earlier version: use it once; it is rewritten encrypted below.
    return { value: JSON.parse(raw) };
  } catch {
    return "lost";
  }
}

/** Reads one stored key back into memory (another tab changed it). */
export async function vaultRefresh(key: string) {
  const owner = deviceOwner();
  if (!owner) return;
  const at = epoch;
  let raw: string | null;
  try {
    raw = localStorage.getItem(key);
  } catch {
    return;
  }
  if (raw === null) {
    if (memory.delete(key)) emit();
    return;
  }
  const read = await readStored(owner, key, raw);
  if (at !== epoch || typeof read === "string") return;
  memory.set(key, read.value);
  emit();
}

/** Decrypts everything stored for `owner` into memory. Stale answers (the person changed meanwhile) are dropped. */
async function hydrate(owner: string) {
  const at = epoch;
  let keys: string[] = [];
  try {
    keys = Object.keys(localStorage).filter((k) => k.startsWith("trace.outbox.") || k.startsWith("trace.draft."));
  } catch {
    // Storage blocked: nothing was stored.
  }
  for (const key of keys) {
    // Each key belongs to the person its name says; others are the wipe's business.
    if (!key.includes(`.${owner}`)) continue;
    let raw: string | null;
    try {
      raw = localStorage.getItem(key);
    } catch {
      continue;
    }
    if (raw === null) continue;
    const read = await readStored(owner, key, raw);
    if (at !== epoch) return;
    if (read === "unavailable") {
      // The key store failed: the stored value may be fine. Keep it untouched, write nothing over it, try again next start.
      held.add(key);
      continue;
    }
    if (read === "lost") {
      // The key loaded and can't open it (another or a lost key, changed text): it can never come back, so drop it.
      try {
        localStorage.removeItem(key);
      } catch {
        // Nothing to drop.
      }
      continue;
    }
    // Anything written since load is joined with what was stored, never skipped.
    if (!memory.has(key)) memory.set(key, read.value);
    else {
      const current = memory.get(key);
      const merge = mergers.find((m) => key.startsWith(m.prefix))?.merge;
      const joined = merge ? merge(read.value, current) : current;
      if (joined !== current) {
        memory.set(key, joined);
        vaultSet(key, joined, false);
      }
    }
    if (!isEncrypted(raw)) {
      // Plain text left by an earlier version: encrypt it, or drop it when this browser can't.
      try {
        localStorage.removeItem(key);
      } catch {
        // Nothing to drop.
      }
      vaultSet(key, memory.get(key), false);
    }
  }
  if (at === epoch) {
    ready = true;
    emit();
  }
}

/** Starts (once per person) loading what is stored; resolves when memory is filled. */
export function startVault(): Promise<void> {
  const owner = deviceOwner();
  if (!owner) {
    ready = true;
    return Promise.resolve();
  }
  started ??= hydrate(owner);
  return started;
}

/** Resolves when every write started so far has reached storage (or been dropped). */
export function vaultFlush(): Promise<void> {
  return writes;
}

/** Tests: forget everything held in memory and start over. */
export function resetVault() {
  epoch += 1;
  memory.clear();
  held.clear();
  forgetKeys();
  ready = false;
  started = null;
  writes = Promise.resolve();
}

// Another person signed in, or nobody is: memory is emptied (device-owner.ts wiped the storage), then the new person's data loads.
onOwnerChange(() => {
  resetVault();
  emit();
  void startVault();
});

if (typeof window !== "undefined") void startVault();
