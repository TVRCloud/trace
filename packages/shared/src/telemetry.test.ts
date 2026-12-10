import { describe, expect, it } from "vitest";
import { createBufferedReporter, formatClient, isConfigured, noopReporter, parseClient, redact, redactText, scrubSentryEvent, toSafeError } from "./telemetry";

describe("redact", () => {
  it("masks sensitive keys at any depth", () => {
    const out = redact({
      userId: "0190a1b2",
      body: { email: "a@b.co", password: "hunter2hunter2", nested: { sessionToken: "abc", amount: 34900 } },
      headers: { authorization: "Bearer x", cookie: "s=1" },
      route: "/accounts",
    });
    expect(out).toEqual({
      userId: "0190a1b2",
      body: "[redacted]",
      headers: { authorization: "[redacted]", cookie: "[redacted]" },
      route: "/accounts",
    });
  });

  it("keeps harmless keys that only contain a short sensitive word", () => {
    expect(redact({ fileName: "a.ts", spinner: true })).toEqual({ fileName: "a.ts", spinner: true });
  });

  it("masks sensitive-looking text inside values", () => {
    expect(redactText("user a.b@example.com failed")).toBe("user [email] failed");
    expect(redactText("Authorization: Bearer abc.def-123")).toBe("Authorization: [credential]");
    // drizzle's query errors carry the bound values, which can span lines.
    expect(redactText("Failed query: insert\nparams: id,u1,expense,Rahul\nnote line two")).toBe("Failed query: insert\nparams: [redacted]");
    expect(redactText("Failed query: x\nparams: a,b\n    at f (x.ts:1)")).toBe("Failed query: x\nparams: [redacted]\n    at f (x.ts:1)");
    // Many repeated markers stay fast (no backtracking).
    const many = "\nparams:".repeat(50_000);
    const t0 = Date.now();
    expect(redactText(many)).toBe("\nparams: [redacted]");
    expect(Date.now() - t0).toBeLessThan(500);
    expect(redactText("card 4111 1111 1111 1111")).toBe("card [number]");
    expect(redactText("paid swiggy@icici")).toBe("paid [upi]");
    expect(redactText("Rs 349.00 debited, ₹1,200 left")).toBe("[amount] debited, [amount] left");
    expect(redactText("key etk_abcdefghijklmnop1234")).toBe("key [api-key]");
  });

  it("turns errors into plain, redacted objects", () => {
    const out = redact(new TypeError("no user x@y.io")) as { name: string; message: string };
    expect(out.name).toBe("TypeError");
    expect(out.message).toBe("no user [email]");
  });

  it("stays bounded on deep or huge input", () => {
    const deep: Record<string, unknown> = {};
    let cur = deep;
    for (let i = 0; i < 10; i++) cur = (cur.n = {}) as Record<string, unknown>;
    expect(JSON.stringify(redact(deep))).toContain("[depth]");
    expect((redact("x".repeat(5000)) as string).length).toBeLessThan(2100);
  });
});

describe("toSafeError", () => {
  it("wraps non-errors and redacts the message", () => {
    expect(toSafeError("bad a@b.co").message).toBe("bad [email]");
    expect(toSafeError(new RangeError("x")).name).toBe("RangeError");
  });
});

describe("client header", () => {
  it("round-trips and rejects junk", () => {
    expect(parseClient(formatClient("android", "0.6.0"))).toEqual({ platform: "android", version: "0.6.0" });
    expect(parseClient("<script>")).toEqual({ platform: "unknown", version: "unknown" });
    expect(parseClient(null).platform).toBe("unknown");
  });
});

describe("isConfigured", () => {
  it("treats empty and the placeholder as off", () => {
    expect(isConfigured("")).toBe(false);
    expect(isConfigured("REPLACE_ME")).toBe(false);
    expect(isConfigured("https://k@o1.ingest.sentry.io/2")).toBe(true);
  });
});

describe("createBufferedReporter", () => {
  it("queues calls until a reporter is attached, then forwards", () => {
    const calls: string[] = [];
    const buffered = createBufferedReporter();
    buffered.setUser("u1");
    buffered.captureError(new Error("early"));
    buffered.attach({ ...noopReporter, setUser: (id) => calls.push(`user:${id}`), captureError: (e) => calls.push(`error:${(e as Error).message}`) });
    buffered.captureError(new Error("late"));
    expect(calls).toEqual(["user:u1", "error:early", "error:late"]);
  });
});

describe("scrubSentryEvent", () => {
  it("keeps only the user id and strips request details", () => {
    const event = scrubSentryEvent({
      user: { id: "u1", email: "a@b.co", ip_address: "1.2.3.4" },
      request: { url: "https://app/x?token=abc", method: "GET", headers: { cookie: "s" }, data: { password: "p" } },
      exception: { values: [{ value: "failed for a@b.co" }] },
      breadcrumbs: [{ message: "fetch", data: { url: "/api/x?email=a@b.co", amount: 5 } }],
      extra: { otp: "1234" },
    });
    expect(event.user).toEqual({ id: "u1" });
    expect(event.request).toEqual({ url: "https://app/x", method: "GET" });
    expect(event.exception.values[0]!.value).toBe("failed for [email]");
    expect(event.breadcrumbs[0]!.data).toEqual({ url: "/api/x", amount: "[redacted]" });
    expect(event.extra).toEqual({ otp: "[redacted]" });
  });
});
