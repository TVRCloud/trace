import { afterEach, describe, expect, it, vi } from "vitest";

function fakeStorage(initial: Record<string, string> = {}): Storage {
  const store = { ...initial } as Record<string, string>;
  Object.defineProperties(store, {
    getItem: { value: (k: string) => (Object.hasOwn(store, k) ? store[k] : null) },
    setItem: { value: (k: string, v: string) => (store[k] = String(v)) },
    removeItem: { value: (k: string) => delete store[k] },
  });
  return store as unknown as Storage;
}

/** A fresh page load: modules reset, storage as given, keys in `keys` (the IndexedDB stand-in) or none at all (no encryption). */
async function pageLoad(initial: Record<string, string>, keys: Map<string, CryptoKey> | null) {
  const storage = fakeStorage(initial);
  vi.stubGlobal("localStorage", storage);
  vi.resetModules();
  const secure = await import("./secure-store");
  if (keys) secure.setKeyStore({ get: async (o) => keys.get(o), put: async (o, k) => void keys.set(o, k) });
  const owner = await import("./device-owner");
  const vault = await import("./vault");
  const drafts = await import("./drafts");
  await vault.startVault();
  return { storage, ...owner, ...vault, ...drafts };
}

afterEach(() => vi.unstubAllGlobals());

describe("vault", () => {
  it("stores encrypted and reads back after a reload", async () => {
    const keys = new Map<string, CryptoKey>();
    const first = await pageLoad({ "trace.owner": "u1" }, keys);
    first.vaultSet("trace.outbox.v2.u1", [{ key: "k", label: "₹249 · Swiggy" }]);
    await first.vaultFlush();
    const raw = first.storage.getItem("trace.outbox.v2.u1") as string;
    expect(raw).toMatch(/^enc1:/);
    expect(raw).not.toContain("Swiggy");

    const second = await pageLoad({ "trace.owner": "u1", "trace.outbox.v2.u1": raw }, keys);
    expect(second.vaultGet("trace.outbox.v2.u1")).toEqual([{ key: "k", label: "₹249 · Swiggy" }]);
    expect(second.vaultReady()).toBe(true);
  });

  it("encrypts plain text left by an earlier version", async () => {
    const keys = new Map<string, CryptoKey>();
    const page = await pageLoad({ "trace.owner": "u1", "trace.draft.u1.tx": '{"amount":"249"}' }, keys);
    expect(page.readDraft("tx")).toEqual({ amount: "249" });
    await page.vaultFlush();
    expect(page.storage.getItem("trace.draft.u1.tx")).toMatch(/^enc1:/);
  });

  it("drops stored data whose key is gone", async () => {
    const keys = new Map<string, CryptoKey>();
    const first = await pageLoad({ "trace.owner": "u1" }, keys);
    first.writeDraft("tx", { amount: "1" });
    await first.vaultFlush();
    const raw = first.storage.getItem("trace.draft.u1.tx") as string;
    const page = await pageLoad({ "trace.owner": "u1", "trace.draft.u1.tx": raw }, new Map());
    expect(page.readDraft("tx")).toBeNull();
    expect(page.storage.getItem("trace.draft.u1.tx")).toBeNull();
  });

  it("keeps data in memory only when the browser can't encrypt", async () => {
    const page = await pageLoad({ "trace.owner": "u1" }, null);
    page.writeDraft("tx", { amount: "5" });
    await page.vaultFlush();
    expect(page.readDraft("tx")).toEqual({ amount: "5" });
    expect(Object.keys(page.storage)).toEqual(["trace.owner"]);
  });

  it("drops plain text when the browser can't encrypt", async () => {
    const page = await pageLoad({ "trace.owner": "u1", "trace.draft.u1.tx": '{"amount":"5"}' }, null);
    await page.vaultFlush();
    expect(Object.keys(page.storage)).toEqual(["trace.owner"]);
  });

  it("empties memory and storage when the person changes", async () => {
    const keys = new Map<string, CryptoKey>();
    const page = await pageLoad({ "trace.owner": "u1" }, keys);
    page.writeDraft("tx", { amount: "5" });
    await page.vaultFlush();
    page.claimDevice("u2");
    expect(page.readDraft("tx")).toBeNull();
    expect(Object.keys(page.storage).filter((k) => k.startsWith("trace.draft."))).toEqual([]);
  });

  it("does not write a draft that was cleared before it was stored", async () => {
    const page = await pageLoad({ "trace.owner": "u1" }, new Map());
    page.writeDraft("tx", { amount: "5" });
    page.clearDraft("tx");
    await page.vaultFlush();
    expect(page.storage.getItem("trace.draft.u1.tx")).toBeNull();
  });

  it("keeps stored data and writes nothing over it when the key store fails", async () => {
    const keys = new Map<string, CryptoKey>();
    const first = await pageLoad({ "trace.owner": "u1" }, keys);
    first.writeDraft("tx", { amount: "1" });
    await first.vaultFlush();
    const raw = first.storage.getItem("trace.draft.u1.tx") as string;

    const storage = fakeStorage({ "trace.owner": "u1", "trace.draft.u1.tx": raw });
    vi.stubGlobal("localStorage", storage);
    vi.resetModules();
    const secure = await import("./secure-store");
    secure.setKeyStore({ get: async () => { throw new Error("blocked"); }, put: async () => undefined });
    const vault = await import("./vault");
    const drafts = await import("./drafts");
    await vault.startVault();
    expect(storage.getItem("trace.draft.u1.tx")).toBe(raw);
    drafts.writeDraft("tx", { amount: "2" });
    drafts.clearDraft("tx");
    await vault.vaultFlush();
    expect(storage.getItem("trace.draft.u1.tx")).toBe(raw);

    // Next start with a working key store: still readable.
    const second = await pageLoad({ "trace.owner": "u1", "trace.draft.u1.tx": raw }, keys);
    expect(second.readDraft("tx")).toEqual({ amount: "1" });
  });

  it("joins a write made before the load finished with what was stored", async () => {
    const keys = new Map<string, CryptoKey>();
    const first = await pageLoad({ "trace.owner": "u1" }, keys);
    const old = { key: "a", kind: "transaction.create", userId: "u1", createdAt: 1, status: "pending" };
    first.vaultSet("trace.outbox.v2.u1", [old]);
    await first.vaultFlush();
    const raw = first.storage.getItem("trace.outbox.v2.u1") as string;

    const storage = fakeStorage({ "trace.owner": "u1", "trace.outbox.v2.u1": raw });
    vi.stubGlobal("localStorage", storage);
    vi.resetModules();
    const secure = await import("./secure-store");
    secure.setKeyStore({ get: async (o) => keys.get(o), put: async (o, k) => void keys.set(o, k) });
    await import("./device-owner");
    const queue = await import("./outbox-queue");
    const vault = await import("./vault");
    // What outbox.ts registers (it can't be imported without a browser).
    vault.setVaultMerge("trace.outbox.v2.", (stored, current) => queue.mergeStored(queue.parseEntries(JSON.stringify(stored)), current as never));
    // Written before the stored list was decrypted.
    expect(vault.vaultReady()).toBe(false);
    const fresh = { ...old, key: "b", createdAt: 2 };
    vault.vaultSet("trace.outbox.v2.u1", [fresh]);
    await vault.startVault();
    await vault.vaultFlush();
    expect((vault.vaultGet("trace.outbox.v2.u1") as { key: string }[]).map((e) => e.key)).toEqual(["a", "b"]);
    const reread = await pageLoad({ "trace.owner": "u1", "trace.outbox.v2.u1": storage.getItem("trace.outbox.v2.u1") as string }, keys);
    expect((reread.vaultGet("trace.outbox.v2.u1") as { key: string }[]).map((e) => e.key)).toEqual(["a", "b"]);
  });

  it("does not clear a stored draft before the drafts are loaded", async () => {
    const keys = new Map<string, CryptoKey>();
    const first = await pageLoad({ "trace.owner": "u1" }, keys);
    first.writeDraft("tx", { amount: "1" });
    await first.vaultFlush();
    const raw = first.storage.getItem("trace.draft.u1.tx") as string;

    const storage = fakeStorage({ "trace.owner": "u1", "trace.draft.u1.tx": raw });
    vi.stubGlobal("localStorage", storage);
    vi.resetModules();
    const secure = await import("./secure-store");
    secure.setKeyStore({ get: async (o) => keys.get(o), put: async (o, k) => void keys.set(o, k) });
    const vault = await import("./vault");
    const drafts = await import("./drafts");
    drafts.clearDraft("tx"); // an explicit clear waits for the load
    expect(storage.getItem("trace.draft.u1.tx")).toBe(raw);
    await vault.startVault();
    await Promise.resolve();
    expect(storage.getItem("trace.draft.u1.tx")).toBeNull();
  });
});

