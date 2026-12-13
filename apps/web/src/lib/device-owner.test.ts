import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

/** A localStorage stand-in: items are own enumerable keys, as in browsers, so Object.keys lists them. */
function fakeStorage(initial: Record<string, string> = {}): Storage {
  const store = { ...initial } as Record<string, string>;
  Object.defineProperties(store, {
    getItem: { value: (k: string) => (Object.hasOwn(store, k) ? store[k] : null) },
    setItem: { value: (k: string, v: string) => (store[k] = String(v)) },
    removeItem: { value: (k: string) => delete store[k] },
  });
  return store as unknown as Storage;
}

async function load(initial: Record<string, string>) {
  const storage = fakeStorage(initial);
  vi.stubGlobal("localStorage", storage);
  vi.resetModules();
  const owner = await import("./device-owner");
  const drafts = await import("./drafts");
  const vault = await import("./vault");
  const secure = await import("./secure-store");
  // Encryption needs a key store; browsers use IndexedDB, tests keep keys in memory.
  const keys = new Map<string, CryptoKey>();
  secure.setKeyStore({ get: async (o) => keys.get(o), put: async (o, k) => void keys.set(o, k) });
  return { storage, ...owner, ...drafts, vaultFlush: vault.vaultFlush, vaultReady: vault.startVault };
}

const stored = (storage: Storage) => Object.keys(storage).sort();

describe("device owner", () => {
  beforeEach(() => vi.resetModules());
  afterEach(() => vi.unstubAllGlobals());

  it("keeps the data when the same person's session is checked again", async () => {
    const { storage, claimDevice } = await load({ "trace.owner": "u1", "trace.outbox.v2.u1": "[]", "trace.draft.u1.tx": "{}", "trace.theme": "dark" });
    claimDevice("u1");
    expect(stored(storage)).toEqual(["trace.draft.u1.tx", "trace.outbox.v2.u1", "trace.owner", "trace.theme"]);
  });

  it("wipes saves and drafts when someone else signs in, and keeps device settings", async () => {
    const { storage, claimDevice, deviceOwner } = await load({ "trace.owner": "u1", "trace.outbox.v2.u1": "[]", "trace.draft.u1.tx": "{}", "trace.theme": "dark" });
    const changed = vi.fn();
    const { onOwnerChange } = await import("./device-owner");
    onOwnerChange(changed);
    claimDevice("u2");
    expect(stored(storage)).toEqual(["trace.owner", "trace.theme"]);
    expect(deviceOwner()).toBe("u2");
    expect(changed).toHaveBeenCalledOnce();
  });

  it("wipes everything when the session check finds nobody", async () => {
    const { storage, claimDevice, deviceOwner } = await load({ "trace.owner": "u1", "trace.outbox.v2.u1": "[]", "trace.outbox.v1": "[]", "trace.draft.u1.tx": "{}" });
    claimDevice(null);
    expect(stored(storage)).toEqual([]);
    expect(deviceOwner()).toBeNull();
  });

  it("stamps the end of a session once and keeps the data until 72 hours have passed", async () => {
    const { storage, endDeviceSession, sessionEnded, KEEP_MS } = await load({ "trace.owner": "u1", "trace.outbox.v2.u1": "[]", "trace.draft.u1.tx": "{}" });
    endDeviceSession(1000);
    endDeviceSession(5000);
    expect(storage.getItem("trace.sessionEndedAt")).toBe("1000");
    expect(sessionEnded()).toBe(true);
    endDeviceSession(1000 + KEEP_MS - 1);
    expect(stored(storage)).toContain("trace.outbox.v2.u1");
    endDeviceSession(1000 + KEEP_MS);
    expect(stored(storage)).toEqual([]);
  });

  it("keeps the stamp out of reach of another person and clears it when the owner returns", async () => {
    const { storage, endDeviceSession, claimDevice } = await load({ "trace.owner": "u1", "trace.outbox.v2.u1": "[]" });
    endDeviceSession(1000);
    claimDevice("u1");
    expect(stored(storage)).toEqual(["trace.outbox.v2.u1", "trace.owner"]);
    endDeviceSession(2000);
    claimDevice("u2");
    expect(stored(storage)).toEqual(["trace.owner"]);
  });

  it("seals kept drafts while the session is ended", async () => {
    const { writeDraft, readDraft, endDeviceSession, claimDevice, vaultFlush, vaultReady } = await load({ "trace.owner": "u1" });
    await vaultReady();
    writeDraft("tx", { amount: 249 });
    await vaultFlush();
    endDeviceSession(1000);
    expect(readDraft("tx")).toBeNull();
    claimDevice("u1");
    expect(readDraft("tx")).toEqual({ amount: 249 });
  });

  it("lists only keys that hold someone's data", async () => {
    const { userDataKeys } = await load({});
    expect(userDataKeys(["trace.outbox.v2.u1", "trace.draft.u1.tx", "trace.theme", "trace.owner"])).toEqual(["trace.outbox.v2.u1", "trace.draft.u1.tx"]);
  });
});

describe("drafts", () => {
  afterEach(() => vi.unstubAllGlobals());

  it("keeps each person's drafts under their own id, encrypted", async () => {
    const { storage, writeDraft, readDraft, claimDevice, vaultFlush, vaultReady } = await load({ "trace.owner": "u1" });
    await vaultReady();
    writeDraft("tx", { amount: 249 });
    await vaultFlush();
    expect(storage.getItem("trace.draft.u1.tx")).toMatch(/^enc1:/);
    expect(storage.getItem("trace.draft.u1.tx")).not.toContain("249");
    expect(stored(storage)).toContain("trace.draft.u1.tx");
    expect(readDraft("tx")).toEqual({ amount: 249 });
    claimDevice("u2");
    expect(readDraft("tx")).toBeNull();
  });

  it("keeps nothing while nobody is signed in", async () => {
    const { storage, writeDraft, readDraft } = await load({});
    writeDraft("tx", { amount: 249 });
    expect(stored(storage)).toEqual([]);
    expect(readDraft("tx")).toBeNull();
  });

  it("builds the key from the owner", async () => {
    const { draftKey } = await load({});
    expect(draftKey("u1", "tx")).toBe("trace.draft.u1.tx");
    expect(draftKey(null, "tx")).toBeNull();
  });
});
