import { describe, expect, it } from "vitest";
import { app } from "../index";
import { idempotent } from "./idempotency";
import { WRITE_SAFETY, WRITE_SAFETY_KINDS } from "./write-safety";

// Every write route must say why repeating it is safe (ADR 0032, docs/guidelines/coding.md).
const registered = () =>
  [...new Set(app.routes.filter((r) => r.method !== "GET" && r.method !== "ALL").map((r) => `${r.method} ${r.path}`))].sort();

describe("write safety table", () => {
  it("covers every non-GET route", () => {
    const missing = registered().filter((r) => !(r in WRITE_SAFETY));
    expect(
      missing,
      `New write route(s) without a retry-safety entry: ${missing.join(", ")}. Add each to apps/api/src/lib/write-safety.ts and pick how a repeat stays safe: ${Object.keys(WRITE_SAFETY_KINDS).join(", ")} (ADR 0032).`,
    ).toEqual([]);
  });

  it("has no entry for a route that no longer exists", () => {
    const known = new Set(registered());
    expect(Object.keys(WRITE_SAFETY).filter((r) => !known.has(r))).toEqual([]);
  });

  it("uses only the documented kinds", () => {
    for (const kind of Object.values(WRITE_SAFETY)) expect(Object.keys(WRITE_SAFETY_KINDS)).toContain(kind);
  });

  // Every signed-in write honours Idempotency-Key (ADR 0032 amendment 2026-12-21): the `idempotent` middleware must be
  // mounted on its path. Better Auth's /api/auth/* is not ours.
  it("mounts the Idempotency-Key middleware on every signed-in write route", () => {
    const mounts = app.routes.filter((r) => r.handler === idempotent);
    const covered = (method: string, path: string) =>
      mounts.some((m) => (m.method === "ALL" || m.method === method) && (m.path === path || (m.path.endsWith("/*") && (path + "/").startsWith(m.path.slice(0, -1)))));
    const missing = registered().filter((r) => {
      const [method, path] = r.split(" ") as [string, string];
      return !path.startsWith("/api/auth/") && !covered(method, path);
    });
    expect(missing, `Write route(s) without the idempotent middleware: ${missing.join(", ")}. Add it after limitWrites in the module's router.use.`).toEqual([]);
  });

  // The middleware must run after the sign-in check, or an unsigned request could claim a key.
  it("mounts the idempotent middleware after requireAuth or requireAdmin", () => {
    const routes = app.routes;
    const covers = (from: string, path: string) => from === path || (from.endsWith("/*") && (path + "/").startsWith(from.slice(0, -1)));
    const bad = routes
      .map((m, i) => ({ m, i }))
      .filter(({ m }) => m.handler === idempotent)
      .filter(({ m, i }) => !routes.slice(0, i).some((r) => (r.handler.name === "requireAuth" || r.handler.name === "requireAdmin") && covers(r.path, m.path)))
      .map(({ m }) => `${m.method} ${m.path}`);
    expect(bad).toEqual([]);
  });

  it("the replay kind is only used where a repeat cannot be made safe by design", () => {
    expect(Object.entries(WRITE_SAFETY).filter(([, k]) => k === "idempotency-key").map(([r]) => r)).toEqual(["POST /api/admin/announcements"]);
  });

  // The kind is read from the last route that matches the request. A middleware or catch-all registered after a replay
  // route would take that place and silently turn replay off; this finds it.
  it("resolves every idempotency-key route to itself as the last matching route", () => {
    for (const route of Object.keys(WRITE_SAFETY).filter((r) => WRITE_SAFETY[r] === "idempotency-key")) {
      const [method, path] = route.split(" ") as [string, string];
      const url = path.replace(/:[A-Za-z]+/g, "x");
      // Hono's router answers [[[handler, route], params], ...] in registration order; the last route is the one routePath(c, -1) reads.
      const matched = (app.router.match(method, url)[0] as unknown as [[unknown, { method: string; path: string }], unknown][]).map(([[, r]]) => r);
      const last = matched.at(-1);
      expect(`${last?.method} ${last?.path}`, `last route matching ${route}`).toBe(route);
    }
  });
});
