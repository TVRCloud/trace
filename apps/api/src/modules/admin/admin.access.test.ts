import { afterEach, describe, expect, it, vi } from "vitest";

// The access matrix (ADR 0021): every /api/admin route, found from the
// OpenAPI document so a new route is covered automatically, must refuse a
// signed-out caller (401) and a signed-in non-admin (403) before any handler
// or database work runs.

const session = vi.hoisted(() => ({ current: null as null | { user: { id: string; role: string }; session: { id: string } } }));
vi.mock("../../lib/session", async (original) => ({
  ...(await original<typeof import("../../lib/session")>()),
  getSession: async () => session.current,
}));

const { default: app } = await import("../../index");
const env = { BETTER_AUTH_SECRET: "x".repeat(32), BETTER_AUTH_URL: "http://localhost:5173" };
const ctx = { waitUntil: () => {}, passThroughOnException: () => {}, props: {} };

async function adminRoutes(): Promise<{ method: string; path: string }[]> {
  const doc = (await (await app.fetch(new Request("http://localhost/api/openapi.json"), env, ctx)).json()) as { paths: Record<string, Record<string, unknown>> };
  return Object.entries(doc.paths)
    .filter(([path]) => path.startsWith("/api/admin"))
    .flatMap(([path, ops]) => Object.keys(ops).map((method) => ({ method: method.toUpperCase(), path: path.replace(/\{[^}]+\}/g, "x") })));
}

function call(method: string, path: string) {
  return app.fetch(
    new Request(`http://localhost${path}`, {
      method,
      headers: { "content-type": "application/json", origin: "http://localhost:5173" },
      body: method === "GET" ? undefined : JSON.stringify({ value: true, expectedUpdatedAt: null }),
    }),
    env,
    ctx,
  );
}

afterEach(() => {
  session.current = null;
});

describe("admin routes access", () => {
  it("finds the admin routes, including the user list", async () => {
    const routes = await adminRoutes();
    expect(routes.length).toBeGreaterThanOrEqual(5);
    expect(routes).toContainEqual({ method: "GET", path: "/api/admin/users" });
  });

  it("refuses signed-out callers with 401", async () => {
    vi.spyOn(console, "warn").mockImplementation(() => {});
    for (const { method, path } of await adminRoutes()) {
      const res = await call(method, path);
      expect(res.status, `${method} ${path}`).toBe(401);
      expect(res.headers.get("cache-control")).toBe("no-store");
    }
  });

  it("refuses non-admins with 403", async () => {
    vi.spyOn(console, "warn").mockImplementation(() => {});
    session.current = { user: { id: "u1", role: "user" }, session: { id: "s1" } };
    for (const { method, path } of await adminRoutes()) {
      const res = await call(method, path);
      expect(res.status, `${method} ${path}`).toBe(403);
      expect(((await res.json()) as { code: string }).code).toBe("FORBIDDEN");
    }
  });

  it("refuses admin changes from another origin or without JSON", async () => {
    vi.spyOn(console, "warn").mockImplementation(() => {});
    session.current = { user: { id: "a1", role: "admin" }, session: { id: "s1" } };
    const base = { method: "PUT", body: JSON.stringify({ value: "sheet", expectedUpdatedAt: null }) };
    const evil = await app.fetch(
      new Request("http://localhost/api/admin/config/auth_look", { ...base, headers: { "content-type": "application/json", origin: "https://evil.example" } }),
      env,
      ctx,
    );
    expect(evil.status).toBe(403);
    const form = await app.fetch(
      new Request("http://localhost/api/admin/config/auth_look", { ...base, headers: { "content-type": "text/plain", origin: "http://localhost:5173" } }),
      env,
      ctx,
    );
    expect(form.status).toBe(403);
  });
});
