import { SECURE_DB } from "./device-owner";

// Encryption at rest for what this browser keeps of a person's money data
// (waiting saves, form drafts). AES-GCM through WebCrypto with one key per
// signed-in person. The key is non-extractable and lives in IndexedDB (a
// CryptoKey can be stored there without its bytes ever being readable by
// script), so a copy of localStorage alone, or an XSS that reads storage text,
// gets ciphertext. Sign-out deletes the key database, which makes any
// ciphertext left behind unreadable. Without WebCrypto or IndexedDB nothing is
// stored: callers keep the data in memory only.

const STORE = "keys";
const VERSION = "enc1";

/** Where the keys live. Swapped in tests, which run without IndexedDB. */
export type KeyStore = {
  get(owner: string): Promise<CryptoKey | undefined>;
  put(owner: string, key: CryptoKey): Promise<void>;
  /** Deletes one person's key (a wipe happened while it was being made). */
  remove?(owner: string): Promise<void>;
};

function idbRequest<T>(request: IDBRequest<T>): Promise<T> {
  return new Promise((resolve, reject) => {
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

function openDb(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const open = indexedDB.open(SECURE_DB, 1);
    open.onupgradeneeded = () => open.result.createObjectStore(STORE);
    open.onsuccess = () => resolve(open.result);
    open.onerror = () => reject(open.error);
  });
}

const indexedDbStore: KeyStore = {
  async get(owner) {
    const db = await openDb();
    try {
      return (await idbRequest(db.transaction(STORE).objectStore(STORE).get(owner))) as CryptoKey | undefined;
    } finally {
      db.close();
    }
  },
  async put(owner, key) {
    const db = await openDb();
    try {
      const tx = db.transaction(STORE, "readwrite");
      tx.objectStore(STORE).put(key, owner);
      await new Promise<void>((resolve, reject) => {
        tx.oncomplete = () => resolve();
        tx.onerror = () => reject(tx.error);
        tx.onabort = () => reject(tx.error);
      });
    } finally {
      db.close();
    }
  },
  async remove(owner) {
    const db = await openDb();
    try {
      const tx = db.transaction(STORE, "readwrite");
      tx.objectStore(STORE).delete(owner);
      await new Promise<void>((resolve, reject) => {
        tx.oncomplete = () => resolve();
        tx.onerror = () => reject(tx.error);
        tx.onabort = () => reject(tx.error);
      });
    } finally {
      db.close();
    }
  },
};

let store: KeyStore = indexedDbStore;
// Bumped when the keys are forgotten (the owner changed and the stored data was wiped): a key still being made then is stale.
let generation = 0;
const keys = new Map<string, Promise<CryptoKey | null>>();

/** Tests only: use another key store (and forget cached keys). */
export function setKeyStore(next: KeyStore | null) {
  store = next ?? indexedDbStore;
  generation += 1;
  keys.clear();
}

/** Forgets the keys held in memory (the database itself is deleted by the device-owner wipe). */
export function forgetKeys() {
  generation += 1;
  keys.clear();
}

/** Whether this browser can encrypt: WebCrypto plus IndexedDB (or a test store). */
export function secureAvailable(): boolean {
  return typeof crypto !== "undefined" && !!crypto.subtle && (store !== indexedDbStore || typeof indexedDB !== "undefined");
}

async function loadKey(owner: string): Promise<CryptoKey | null> {
  const at = generation;
  const current = store;
  try {
    const found = await current.get(owner);
    if (found) return found;
    const fresh = await crypto.subtle.generateKey({ name: "AES-GCM", length: 256 }, false, ["encrypt", "decrypt"]);
    await current.put(owner, fresh);
    if (at !== generation) {
      // A wipe (sign-out, another person) ran while the key was being saved: it must not outlive the wipe.
      // Unless a newer attempt for this person already started, which may have picked this key up.
      if (!keys.has(owner)) await current.remove?.(owner).catch(() => undefined);
      return null;
    }
    return fresh;
  } catch {
    // IndexedDB blocked (private window, policy) or WebCrypto failed: no encryption, so nothing is stored.
    return null;
  }
}

function keyFor(owner: string): Promise<CryptoKey | null> {
  if (!secureAvailable()) return Promise.resolve(null);
  let key = keys.get(owner);
  if (!key) {
    key = loadKey(owner);
    keys.set(owner, key);
    // A failed attempt is not cached: the next call tries again.
    const attempt = key;
    void key.then((k) => {
      if (!k && keys.get(owner) === attempt) keys.delete(owner);
    });
  }
  return key;
}

const toBase64 = (bytes: Uint8Array) => btoa(String.fromCharCode(...bytes));
const fromBase64 = (text: string) => Uint8Array.from(atob(text), (c) => c.charCodeAt(0));

/** Whether a stored string is one of ours (anything else is old plain text). */
export function isEncrypted(stored: string): boolean {
  return stored.startsWith(`${VERSION}:`);
}

/**
 * Encrypts `text` for `owner`; `slot` (the storage key) is bound into the
 * ciphertext so a value can't be moved to another key. Null when this browser
 * can't encrypt.
 */
export async function encryptText(owner: string, slot: string, text: string): Promise<string | null> {
  const key = await keyFor(owner);
  if (!key) return null;
  try {
    const iv = crypto.getRandomValues(new Uint8Array(12));
    const data = await crypto.subtle.encrypt({ name: "AES-GCM", iv, additionalData: new TextEncoder().encode(slot) }, key, new TextEncoder().encode(text));
    return `${VERSION}:${toBase64(iv)}:${toBase64(new Uint8Array(data))}`;
  } catch {
    return null;
  }
}

/**
 * What opening a stored value came to: the text; "lost" when the key loaded but
 * can't open it (another or a lost key, changed text: it can never be read);
 * "unavailable" when the key store failed or this browser can't decrypt (the
 * value may still be fine, try again later).
 */
export type Opened = { status: "ok"; text: string } | { status: "lost" } | { status: "unavailable" };

export async function openText(owner: string, slot: string, stored: string): Promise<Opened> {
  const [version, iv, data] = stored.split(":");
  if (version !== VERSION || !iv || !data) return { status: "lost" };
  const key = await keyFor(owner);
  if (!key) return { status: "unavailable" };
  try {
    const plain = await crypto.subtle.decrypt({ name: "AES-GCM", iv: fromBase64(iv), additionalData: new TextEncoder().encode(slot) }, key, fromBase64(data));
    return { status: "ok", text: new TextDecoder().decode(plain) };
  } catch {
    return { status: "lost" };
  }
}

/** Decrypts what `encryptText` made; null when the key is gone, the text was changed or it isn't ours. */
export async function decryptText(owner: string, slot: string, stored: string): Promise<string | null> {
  const opened = await openText(owner, slot, stored);
  return opened.status === "ok" ? opened.text : null;
}
