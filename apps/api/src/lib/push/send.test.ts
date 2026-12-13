import { describe, expect, it, vi } from "vitest";
import { type PushMessage, buildBody, sendPush, ttlSeconds } from "./send";

// One FCM message: its shape (data-only, high priority), and what each answer from Google means.

const auth = { projectId: "proj-1", accessToken: "access" };
const message: PushMessage = { id: "n1", kind: "bill_due", title: "Rent is due tomorrow", body: "Tap to add it or skip it.", link: "/recurring", u: "abcdefabcdefabcd" };
const reply = (status: number, body: unknown = {}) => vi.fn(async () => new Response(JSON.stringify(body), { status }));

describe("the message", () => {
  it("is data-only with all-string values (and the recipient's mark), HIGH priority, a ttl and no collapse key", () => {
    const { message: m } = buildBody("tok", message);
    expect(m).not.toHaveProperty("notification");
    expect(m.token).toBe("tok");
    expect(m.data).toEqual({ id: "n1", kind: "bill_due", title: "Rent is due tomorrow", body: "Tap to add it or skip it.", link: "/recurring", u: "abcdefabcdefabcd" });
    expect(Object.values(m.data).every((v) => typeof v === "string")).toBe(true);
    expect(m.android).toEqual({ priority: "HIGH", ttl: "43200s" });
  });

  it("holds a bill 12 hours, a recap 24 hours, anything else 6 hours", () => {
    expect(ttlSeconds("bill_due")).toBe(12 * 3600);
    expect(ttlSeconds("weekly_recap")).toBe(24 * 3600);
    expect(ttlSeconds("announcement")).toBe(24 * 3600);
    for (const kind of ["budget_near", "budget_over", "review_digest", "summary", "test"]) expect(ttlSeconds(kind)).toBe(6 * 3600);
  });

  it("posts to the project's send URL with the bearer token, and carries no amounts", async () => {
    const fetcher = reply(200, { name: "x" });
    expect(await sendPush(auth, "tok", message, fetcher as unknown as typeof fetch)).toBe("ok");
    const [url, init] = fetcher.mock.calls[0] as unknown as [string, RequestInit];
    expect(url).toBe("https://fcm.googleapis.com/v1/projects/proj-1/messages:send");
    expect((init.headers as Record<string, string>).authorization).toBe("Bearer access");
    expect(JSON.stringify(JSON.parse(String(init.body)).message.data)).not.toMatch(/[₹$]|\d{3,}/);
  });
});

describe("the answer", () => {
  const run = (status: number, body?: unknown) => sendPush(auth, "tok", message, reply(status, body) as unknown as typeof fetch);

  it("404 (UNREGISTERED) means the token is gone", async () => {
    expect(await run(404, { error: { status: "NOT_FOUND", details: [{ errorCode: "UNREGISTERED" }] } })).toBe("dead");
  });

  it("400 is the token's fault only when Google names the token", async () => {
    expect(await run(400, { error: { status: "INVALID_ARGUMENT", message: "The registration token is not a valid FCM registration token" } })).toBe("dead");
    expect(await run(400, { error: { status: "INVALID_ARGUMENT", message: "Invalid value at 'message.android.ttl'" } })).toBe("rejected");
  });

  it("a 403 naming a sender id mismatch means the token is for another project: gone", async () => {
    expect(await run(403, { error: { status: "PERMISSION_DENIED", message: "SenderId mismatch", details: [{ errorCode: "SENDER_ID_MISMATCH" }] } })).toBe("dead");
  });

  it("other 403s and 5xx are kept for the next run, with no charge", async () => {
    for (const status of [500, 503, 403]) expect(await run(status)).toBe("retry");
  });

  it("429 is a rate limit: the run stops", async () => {
    expect(await run(429)).toBe("limited");
  });

  it("401 means our access token is bad", async () => {
    expect(await run(401)).toBe("unauthorized");
  });

  it("a network error is a retry, and never throws", async () => {
    const fetcher = vi.fn(async () => {
      throw new Error("offline");
    });
    expect(await sendPush(auth, "tok", message, fetcher as unknown as typeof fetch)).toBe("retry");
  });
});
