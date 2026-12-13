import { afterEach, describe, expect, it, vi } from "vitest";
import { type KeyStore, decryptText, encryptText, forgetKeys, isEncrypted, openText, secureAvailable, setKeyStore } from "./secure-store";

function memoryStore(): KeyStore & { keys: Map<string, CryptoKey> } {
  const keys = new Map<string, CryptoKey>();
  return { keys, get: async (o) => keys.get(o), put: async (o, k) => void keys.set(o, k) };
}

afterEach(() => {
  setKeyStore(null);
  vi.unstubAllGlobals();
});

describe("secure store", () => {
  it("round-trips text and never stores it in the clear", async () => {
    setKeyStore(memoryStore());
    const sealed = await encryptText("u1", "slot", '{"amount":24900}');
    expect(sealed).not.toBeNull();
    expect(isEncrypted(sealed as string)).toBe(true);
    expect(sealed).not.toContain("24900");
    expect(await decryptText("u1", "slot", sealed as string)).toBe('{"amount":24900}');
  });

  it("uses a fresh nonce every time", async () => {
    setKeyStore(memoryStore());
    expect(await encryptText("u1", "slot", "x")).not.toBe(await encryptText("u1", "slot", "x"));
  });

  it("creates a non-extractable key once per person", async () => {
    const store = memoryStore();
    setKeyStore(store);
    await encryptText("u1", "slot", "x");
    await encryptText("u1", "slot", "y");
    expect(store.keys.size).toBe(1);
    const key = store.keys.get("u1") as CryptoKey;
    expect(key.extractable).toBe(false);
    await expect(crypto.subtle.exportKey("raw", key)).rejects.toThrow();
  });

  it("does not open for another person, another slot or changed text", async () => {
    setKeyStore(memoryStore());
    const sealed = (await encryptText("u1", "slot", "secret")) as string;
    expect(await decryptText("u2", "slot", sealed)).not.toBe("secret");
    expect(await decryptText("u1", "other-slot", sealed)).toBeNull();
    const parts = sealed.split(":");
    parts[2] = `${parts[2]?.slice(0, -4)}AAAA`;
    expect(await decryptText("u1", "slot", parts.join(":"))).toBeNull();
  });

  it("cannot read once the key is gone (sign-out deletes it)", async () => {
    const store = memoryStore();
    setKeyStore(store);
    const sealed = (await encryptText("u1", "slot", "secret")) as string;
    store.keys.clear();
    setKeyStore(store);
    expect(await decryptText("u1", "slot", sealed)).toBeNull();
  });

  it("stores nothing when WebCrypto or IndexedDB is missing", async () => {
    // No IndexedDB in this environment and no test store: not available.
    expect(secureAvailable()).toBe(false);
    expect(await encryptText("u1", "slot", "x")).toBeNull();
    vi.stubGlobal("crypto", undefined);
    setKeyStore(memoryStore());
    expect(secureAvailable()).toBe(false);
    expect(await encryptText("u1", "slot", "x")).toBeNull();
  });

  it("stores nothing when the key store fails", async () => {
    setKeyStore({ get: async () => { throw new Error("blocked"); }, put: async () => undefined });
    expect(await encryptText("u1", "slot", "x")).toBeNull();
  });

  it("tells a lost key from a failing key store", async () => {
    setKeyStore(memoryStore());
    const sealed = (await encryptText("u1", "slot", "secret")) as string;
    expect(await openText("u1", "slot", sealed)).toMatchObject({ status: "ok" });
    setKeyStore(memoryStore());
    expect(await openText("u1", "slot", sealed)).toEqual({ status: "lost" });
    setKeyStore({ get: async () => { throw new Error("blocked"); }, put: async () => undefined });
    expect(await openText("u1", "slot", sealed)).toEqual({ status: "unavailable" });
  });

  it("deletes a key again when a wipe happened while it was being saved", async () => {
    const keys = new Map<string, CryptoKey>();
    let release: () => void = () => undefined;
    const gate = new Promise<void>((r) => (release = r));
    setKeyStore({
      get: async (o) => keys.get(o),
      put: async (o, k) => {
        await gate;
        keys.set(o, k);
      },
      remove: async (o) => void keys.delete(o),
    });
    const pending = encryptText("u1", "slot", "x");
    await new Promise((r) => setTimeout(r, 0));
    forgetKeys();
    release();
    expect(await pending).toBeNull();
    expect(keys.size).toBe(0);
  });
});

