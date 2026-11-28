import { afterEach, describe, expect, it, vi } from "vitest";
import { log } from "./log";
import { runWithContext } from "./request-context";
import { createSentryReporter } from "./sentry";

const ctx = { requestId: "ray-1", platform: "android", version: "0.6.0", method: "POST", path: "/api/x", userId: "user-1", startedAt: 0 };

afterEach(() => vi.restoreAllMocks());

describe("Sentry adapter (Worker)", () => {
  it("posts one redacted envelope with the user id, client and request id", async () => {
    const fetchMock = vi.spyOn(globalThis, "fetch").mockResolvedValue(new Response(null));
    const pending: Promise<unknown>[] = [];
    const reporter = createSentryReporter("https://pubkey@o1.ingest.sentry.io/42", { release: "api@test", waitUntil: (p) => pending.push(p) });

    runWithContext(ctx, () => reporter.captureError(new Error("no row for a@b.co"), { extra: { password: "x", step: 2 } }));
    await Promise.all(pending);

    const [url, init] = fetchMock.mock.calls[0]!;
    expect(String(url)).toBe("https://o1.ingest.sentry.io/api/42/envelope/?sentry_key=pubkey&sentry_version=7");
    const event = JSON.parse(String((init as RequestInit).body).split("\n")[2]!);
    expect(event.user).toEqual({ id: "user-1" });
    expect(event.tags).toMatchObject({ platform: "api", client: "android/0.6.0", requestId: "ray-1" });
    expect(event.exception.values[0].value).toBe("no row for [email]");
    expect(event.extra).toEqual({ password: "[redacted]", step: 2 });
  });

  it("never throws, even when sending fails", () => {
    vi.spyOn(globalThis, "fetch").mockRejectedValue(new Error("offline"));
    const reporter = createSentryReporter("https://k@o1.ingest.sentry.io/1", { release: "r", waitUntil: () => {} });
    expect(() => reporter.captureError("x")).not.toThrow();
  });
});

describe("log", () => {
  it("writes one JSON line with request context and redacted fields", () => {
    const spy = vi.spyOn(console, "log").mockImplementation(() => {});
    runWithContext(ctx, () => log("info", "auth.sign_in", { outcome: "success", email: "a@b.co" }));
    const line = JSON.parse(spy.mock.calls[0]![0] as string);
    expect(line).toMatchObject({ level: "info", event: "auth.sign_in", requestId: "ray-1", userId: "user-1", platform: "android", outcome: "success", email: "[redacted]" });
  });
});
