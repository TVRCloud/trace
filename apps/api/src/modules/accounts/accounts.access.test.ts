import { afterEach, describe, expect, it, vi } from "vitest";

// Every /api/accounts route, found from the OpenAPI document so a new route is
// covered automatically: signed out gets 401, and a write from another site
// gets 403, before any database work runs.

const session = vi.hoisted(() => ({ current: null as null | { user: { id: string }; session: { id: string } } }));
vi.mock("../../lib/session", async (original) => {
  const real = await original<typeof import("../../lib/session")>();
  // requireAuth calls getSession inside its own module, so it is replaced too.
  const requireAuth: typeof real.requireAuth = () => async (c, next) => {
    if (!session.current) return c.json({ code: "UNAUTHORIZED", message: "Please sign in." }, 401);
    c.set("user", session.current.user as never);
    c.set("session", session.current.session as never);
    await next();
  };
  return { ...real, getSession: async () => session.current, requireAuth };
});

const { default: app } = await import("../../index");
const env = { BETTER_AUTH_SECRET: "x".repeat(32), BETTER_AUTH_URL: "http://localhost:5173" };
const ctx = { waitUntil: () => {}, passThroughOnException: () => {}, props: {} };
const ID = "0195f3a0-0000-7000-8000-000000000000";

async function accountRoutes(): Promise<{ method: string; path: string }[]> {
  const doc = (await (await app.fetch(new Request("http://localhost/api/openapi.json"), env, ctx)).json()) as {
    paths: Record<string, Record<string, unknown>>;
  };
  return Object.entries(doc.paths)
    .filter(([path]) => path.startsWith("/api/accounts"))
    .flatMap(([path, ops]) =>
      Object.keys(ops).map((method) => ({ method: method.toUpperCase(), path: path.replace(/\{[^}]+\}/g, ID) })),
    );
}

function call(method: string, path: string, origin = "http://localhost:5173") {
  return app.fetch(
    new Request(`http://localhost${path}`, {
      method,
      headers: { "content-type": "application/json", origin },
      body: method === "GET" || method === "DELETE" ? undefined : JSON.stringify({ name: "x" }),
    }),
    env,
    ctx,
  );
}

afterEach(() => {
  session.current = null;
});

describe("accounts routes access", () => {
  it("finds every accounts route", async () => {
    const routes = await accountRoutes();
    expect(routes).toContainEqual({ method: "GET", path: "/api/accounts" });
    expect(routes).toContainEqual({ method: "POST", path: "/api/accounts" });
    expect(routes.length).toBeGreaterThanOrEqual(6);
  });

  it("refuses signed-out callers with 401", async () => {
    for (const { method, path } of await accountRoutes()) {
      const res = await call(method, path);
      expect(res.status, `${method} ${path}`).toBe(401);
      expect(((await res.json()) as { code: string }).code).toBe("UNAUTHORIZED");
    }
  });

  it("refuses writes from another site with 403", async () => {
    vi.spyOn(console, "warn").mockImplementation(() => {});
    session.current = { user: { id: "u1" }, session: { id: "s1" } };
    for (const { method, path } of await accountRoutes()) {
      if (method === "GET") continue;
      const res = await call(method, path, "https://evil.example");
      expect(res.status, `${method} ${path}`).toBe(403);
    }
  });

  it("checks input before touching the database", async () => {
    session.current = { user: { id: "u1" }, session: { id: "s1" } };
    const res = await call("POST", "/api/accounts");
    expect(res.status).toBe(400);
    const body = (await res.json()) as { code: string; issues: { path: string }[] };
    expect(body.code).toBe("VALIDATION_ERROR");
    expect(body.issues.map((i) => i.path)).toEqual(expect.arrayContaining(["id", "type"]));
  });
});
