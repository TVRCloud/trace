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

async function check(session: unknown, owner: string, extra: Record<string, string> = {}) {
  const storage = fakeStorage({ ...extra, "trace.owner": owner, "trace.outbox.v2.u1": "enc1:a:b", "trace.draft.u1.tx": "enc1:a:b" });
  vi.stubGlobal("localStorage", storage);
  vi.stubGlobal("__APP_RELEASE__", "test");
  vi.stubGlobal("fetch", async () => new Response(JSON.stringify(session), { status: 200 }));
  vi.resetModules();
  const { sessionQuery } = await import("./session-query");
  await (sessionQuery.queryFn as (c: { signal: AbortSignal }) => Promise<unknown>)({ signal: new AbortController().signal });
  return Object.keys(storage).sort();
}

afterEach(() => vi.unstubAllGlobals());

describe("session check", () => {
  it("keeps waiting saves and drafts when the session ended", async () => {
    expect(await check(null, "u1")).toEqual(["trace.draft.u1.tx", "trace.outbox.v2.u1", "trace.owner", "trace.sessionEndedAt"]);
  });

  it("wipes them when the session ended more than 72 hours ago", async () => {
    expect(await check(null, "u1", { "trace.sessionEndedAt": String(Date.now() - 73 * 3600_000) })).toEqual([]);
  });

  it("keeps them when the same person is signed in", async () => {
    expect(await check({ user: { id: "u1" } }, "u1")).toContain("trace.outbox.v2.u1");
  });

  it("wipes them when another person signs in", async () => {
    expect(await check({ user: { id: "u2" } }, "u1")).toEqual(["trace.owner"]);
  });
});
