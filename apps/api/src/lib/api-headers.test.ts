import { Hono } from "hono";
import { describe, expect, it } from "vitest";
import app from "../index";
import { apiHeaders, isLocal } from "./api-headers";

const ctx = { waitUntil: () => {}, passThroughOnException: () => {}, props: {} };
const local = { BETTER_AUTH_SECRET: "x".repeat(32), BETTER_AUTH_URL: "http://localhost:5173" };
const prod = { BETTER_AUTH_SECRET: "x".repeat(32), BETTER_AUTH_URL: "https://app.trace-money.workers.dev" };

describe("API response headers", () => {
  it("sends nosniff and no-store on JSON answers", async () => {
    const res = await app.fetch(new Request("http://localhost/api/nope"), local, ctx);
    expect(res.headers.get("content-type")).toContain("application/json");
    expect(res.headers.get("x-content-type-options")).toBe("nosniff");
    expect(res.headers.get("cache-control")).toBe("no-store");
  });

  it("covers successful answers too", async () => {
    const res = await app.fetch(new Request("http://localhost/api/health"), local, ctx);
    expect(res.status).toBe(200);
    expect(res.headers.get("x-content-type-options")).toBe("nosniff");
    expect(res.headers.get("cache-control")).toBe("no-store");
  });

  it("keeps a route's own caching and leaves non-JSON alone", async () => {
    const mini = new Hono();
    mini.use("*", apiHeaders as never);
    mini.get("/cached", (c) => {
      c.header("cache-control", "public, max-age=60");
      return c.json({ ok: true });
    });
    mini.get("/text", (c) => c.text("hi"));
    const cached = await mini.request("/cached");
    expect(cached.headers.get("cache-control")).toBe("public, max-age=60");
    expect(cached.headers.get("x-content-type-options")).toBe("nosniff");
    expect((await mini.request("/text")).headers.get("x-content-type-options")).toBeNull();
  });
});

describe("OpenAPI document", () => {
  it("is served against a local API", async () => {
    const res = await app.fetch(new Request("http://localhost/api/openapi.json"), local, ctx);
    expect(res.status).toBe(200);
  });

  it("is not served in production", async () => {
    const res = await app.fetch(new Request("https://api.trace-money.workers.dev/api/openapi.json"), prod, ctx);
    expect(res.status).toBe(404);
    expect(((await res.json()) as { code: string }).code).toBe("NOT_FOUND");
  });

  it("tells local from production by BETTER_AUTH_URL", () => {
    expect(isLocal(local as never)).toBe(true);
    expect(isLocal({ BETTER_AUTH_URL: "http://127.0.0.1:5173" } as never)).toBe(true);
    expect(isLocal(prod as never)).toBe(false);
    expect(isLocal({ BETTER_AUTH_URL: "http://localhost.evil.example" } as never)).toBe(false);
    expect(isLocal({ BETTER_AUTH_URL: "" } as never)).toBe(false);
  });
});
