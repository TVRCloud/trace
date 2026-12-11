import { afterEach, describe, expect, it, vi } from "vitest";
import app from "./index";

const env = { BETTER_AUTH_SECRET: "x".repeat(32), BETTER_AUTH_URL: "http://localhost:5173" };
const ctx = { waitUntil: () => {}, passThroughOnException: () => {}, props: {} };

afterEach(() => vi.restoreAllMocks());

describe("API app (request context, end to end)", () => {
  it("returns a request id and logs one redacted access line with the client", async () => {
    const logs = vi.spyOn(console, "warn").mockImplementation(() => {});
    const res = await app.fetch(
      new Request("http://localhost/api/nope?email=a@b.co", { headers: { "x-trace-client": "android/1.0.0", "cf-ray": "ray-123" } }),
      env,
      ctx,
    );
    expect(res.status).toBe(404);
    expect(res.headers.get("x-request-id")).toBe("ray-123");
    const line = JSON.parse(logs.mock.calls.at(-1)![0] as string);
    expect(line).toMatchObject({ event: "http.request", requestId: "ray-123", platform: "android", version: "1.0.0", status: 404, path: "/api/nope" });
    expect(JSON.stringify(line)).not.toContain("a@b.co");
  });

  it("skips the access line for health checks", async () => {
    const logs = vi.spyOn(console, "log").mockImplementation(() => {});
    const res = await app.fetch(new Request("http://localhost/api/health"), env, ctx);
    expect(res.status).toBe(200);
    expect(res.headers.get("x-request-id")).toBeTruthy();
    expect(logs).not.toHaveBeenCalled();
  });

  it("documents the money plan routes and answers 401 to a signed-out plan read (ADR 0036)", async () => {
    vi.spyOn(console, "warn").mockImplementation(() => {});
    vi.spyOn(console, "log").mockImplementation(() => {});
    const doc = await app.fetch(new Request("http://localhost/api/openapi.json"), env, ctx);
    expect(doc.status).toBe(200);
    const paths = ((await doc.json()) as { paths: Record<string, Record<string, unknown>> }).paths;
    expect(paths["/api/plan"]?.get).toBeTruthy();
    expect(paths["/api/categories/buckets"]?.put).toBeTruthy();
    const res = await app.fetch(new Request("http://localhost/api/plan"), env, ctx);
    expect(res.status).toBe(401);
  });
});
