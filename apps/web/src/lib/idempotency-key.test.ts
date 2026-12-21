import { afterEach, beforeAll, describe, expect, it, vi } from "vitest";

// One Idempotency-Key per user action, reused on its retries (ADR 0032 amendment 2026-12-21). These run the real typed
// client with a stubbed fetch, so they prove the key reaches the request headers even with writes in flight together.

vi.stubGlobal("window", { location: { origin: "http://trace.test" }, addEventListener: () => {}, removeEventListener: () => {} });
vi.stubGlobal("navigator", { onLine: true });
vi.mock("./session-expired", () => ({ waitForSignIn: async () => {} }));
vi.mock("./connection", () => ({ markReachable: () => {}, markUnreachable: () => {} }));
vi.mock("./retry", async (original) => ({ ...(await original<typeof import("./retry")>()), backoffDelay: () => 0, rateLimitDelay: () => 0 }));

type Api = typeof import("./api-client").api;
type Req = typeof import("./request").request;
type WithKey = typeof import("./idempotency-key").withKey;
let api: Api;
let request: Req;
let withKey: WithKey;

beforeAll(async () => {
  ({ api } = await import("./api-client"));
  ({ request } = await import("./request"));
  ({ withKey } = await import("./idempotency-key"));
});
afterEach(() => vi.unstubAllGlobals);

const sent: { url: string; key: string | null }[] = [];
const respond = (status: number, body: unknown = {}) => new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });
const stubFetch = (handler: (n: number) => Response | Promise<Response>) => {
  let n = 0;
  vi.stubGlobal("fetch", async (input: Request | string | URL, init?: RequestInit) => {
    const req = new Request(input, init);
    sent.push({ url: new URL(req.url).pathname, key: req.headers.get("idempotency-key") });
    return handler(++n);
  });
};
const account = (name: string) => () => api.api.accounts.$post({ json: { id: name, name, type: "bank" } as never });

describe("Idempotency-Key on writes", () => {
  it("sends a key on a write, and none on a read", async () => {
    sent.length = 0;
    stubFetch(() => respond(200, {}));
    await request(account("a"), { write: true });
    await request(() => api.api.accounts.$get(), {});
    expect(sent[0]!.key).toMatch(/^[0-9a-f-]{36}$/);
    expect(sent[1]!.key).toBeNull();
  });

  it("uses a new key for each action", async () => {
    sent.length = 0;
    stubFetch(() => respond(200, {}));
    await request(account("a"), { write: true });
    await request(account("a"), { write: true });
    expect(sent[0]!.key).not.toBe(sent[1]!.key);
  });

  it("sends the same key again when the same action retries after a lost connection, a 429 or a running first try (503)", async () => {
    sent.length = 0;
    stubFetch((n) => {
      if (n === 1) return respond(429, { code: "RATE_LIMITED", message: "x" });
      if (n === 2) throw new TypeError("Failed to fetch");
      if (n === 3) return respond(503, { code: "IDEMPOTENCY_IN_PROGRESS", message: "x" });
      return respond(200, { ok: true });
    });
    await expect(request(account("a"), { write: true })).resolves.toEqual({ ok: true });
    expect(sent).toHaveLength(4);
    expect(new Set(sent.map((s) => s.key)).size).toBe(1);
  });

  it("does not retry a 409 conflict that is not an idempotency wait", async () => {
    sent.length = 0;
    stubFetch(() => respond(409, { code: "CONFLICT", message: "x" }));
    await expect(request(account("a"), { write: true })).rejects.toMatchObject({ status: 409 });
    expect(sent).toHaveLength(1);
  });

  it("gives writes in flight together each their own key", async () => {
    sent.length = 0;
    stubFetch(async () => {
      await new Promise((r) => setTimeout(r, 5));
      return respond(200, {});
    });
    await Promise.all([request(account("a"), { write: true }), request(account("b"), { write: true }), request(account("c"), { write: true })]);
    expect(new Set(sent.map((s) => s.key)).size).toBe(3);
  });

  it("a queued save sends the key it was given on every try, and the key is not left behind for the next write", async () => {
    sent.length = 0;
    stubFetch(() => respond(200, {}));
    await withKey("entry-1", () => request(account("a"), { write: true }));
    await withKey("entry-1", () => request(account("a"), { write: true }));
    await request(account("b"), { write: true });
    expect(sent.map((s) => s.key).slice(0, 2)).toEqual(["entry-1", "entry-1"]);
    expect(sent[2]!.key).not.toBe("entry-1");
  });
});
