import { afterEach, describe, expect, it, vi } from "vitest";

function fakeStorage(initial: Record<string, string>): Storage {
  const store = { ...initial } as Record<string, string>;
  Object.defineProperties(store, {
    getItem: { value: (k: string) => (Object.hasOwn(store, k) ? store[k] : null) },
    setItem: { value: (k: string, v: string) => (store[k] = String(v)) },
    removeItem: { value: (k: string) => delete store[k] },
  });
  return store as unknown as Storage;
}

afterEach(() => vi.unstubAllGlobals());

describe("session ended notice", () => {
  it("forget wipes saves, drafts, the owner and the stamp", async () => {
    const storage = fakeStorage({ "trace.owner": "u1", "trace.sessionEndedAt": "1", "trace.outbox.v2.u1": "enc1:a:b", "trace.draft.u1.tx": "enc1:a:b", "trace.theme": "dark" });
    vi.stubGlobal("localStorage", storage);
    vi.resetModules();
    vi.doMock("@/lib/outbox", () => ({ clearOutbox: () => undefined }));
    const { forgetWaitingSaves } = await import("./use-session-ended-notice");
    forgetWaitingSaves();
    expect(Object.keys(storage)).toEqual(["trace.theme"]);
  });
});
