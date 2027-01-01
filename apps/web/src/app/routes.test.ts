import { QueryClient } from "@tanstack/react-query";
import { createMemoryHistory, createRouter } from "@tanstack/react-router";
import { describe, expect, it, vi } from "vitest";
import { ADMIN_LINKS } from "@/features/admin/utils/admin-links";

// The route table: every address the app answers today. The navigation change
// may rename pages, but each old address must keep resolving (a page or a
// redirect), so bookmarks and links never break. Add a path here with its route.

// Route modules read `window` while loading (the API client); the tests run in Node.
vi.stubGlobal("window", { location: { origin: "http://localhost" }, addEventListener: () => {}, removeEventListener: () => {} });
const { routeTree } = await import("../routeTree.gen");
const { Route: planRoute } = await import("../routes/_app/plan");

function resolve(path: string) {
  const router = createRouter({ routeTree, context: { queryClient: new QueryClient() }, history: createMemoryHistory({ initialEntries: [path] }) });
  return router.matchRoutes(path).map((m) => m.routeId);
}

// path -> the route id it must end on.
const ROUTES: [string, string][] = [
  ["/", "/"],
  ["/app", "/app/"],
  ["/sign-in", "/_auth/sign-in"],
  ["/sign-up", "/_auth/sign-up"],
  ["/forgot-password", "/_auth/forgot-password"],
  ["/reset-password", "/reset-password"],
  ["/verify-email", "/verify-email"],
  ["/get-app", "/get-app"],
  ["/privacy", "/privacy"],
  ["/terms", "/terms"],
  ["/overview", "/_app/overview"],
  ["/transactions", "/_app/transactions"],
  ["/accounts", "/_app/accounts/"],
  ["/accounts/some-account-id", "/_app/accounts/$accountId"],
  ["/accounts/cards", "/_app/accounts/cards"],
  ["/categories", "/_app/categories"],
  ["/plan", "/_app/plan"],
  // Old addresses, kept as redirects (wave 2.7): budgets live on Plan, cards inside Accounts.
  ["/budgets", "/_app/budgets"],
  ["/plan/trends", "/_app/plan_/trends"],
  ["/plan/budgets", "/_app/plan_/budgets"],
  ["/credit-cards", "/_app/credit-cards"],
  ["/plan/credit-cards", "/_app/plan_/credit-cards"],
  ["/weekly-review", "/_app/weekly-review"],
  ["/recurring", "/_app/recurring"],
  ["/review", "/_app/review"],
  ["/notifications", "/_app/notifications"],
  ["/settings", "/_app/settings"],
  ["/admin", "/_app/admin/"],
  ["/admin/users", "/_app/admin/users"],
  ["/admin/activity", "/_app/admin/activity"],
  ["/admin/controls", "/_app/admin/controls"],
  ["/admin/unmatched", "/_app/admin/unmatched"],
  ["/admin/messages", "/_app/admin/messages"],
];

describe("route table", () => {
  it.each(ROUTES)("%s resolves to %s", (path, routeId) => {
    expect(resolve(path).at(-1)).toBe(routeId);
  });

  it("lists every route in the tree", () => {
    const tree = createRouter({ routeTree, context: { queryClient: new QueryClient() } });
    const leaves = Object.values(tree.routesById)
      .filter((r) => !r.children?.length && r.id !== "__root__")
      .map((r) => r.id);
    expect(leaves.sort()).toEqual(ROUTES.map(([, id]) => id).sort());
  });

  it("every page in the admin menu is a route under /admin, and every admin route is in the menu", () => {
    const routes = ROUTES.filter(([path]) => path.startsWith("/admin")).map(([path]) => path);
    expect(ADMIN_LINKS.map((l) => l.to).sort()).toEqual(routes.sort());
    for (const link of ADMIN_LINKS) expect(resolve(link.to)).toContain("/_app/admin");
  });

  it("keeps only the Plan links' known params", () => {
    const search = planRoute.options.validateSearch as (raw: Record<string, unknown>) => unknown;
    expect(search({ setup: 1 })).toEqual({ setup: 1 });
    expect(search({ setup: "1" })).toEqual({ setup: 1 });
    expect(search({ setup: "weekly" })).toEqual({ setup: "weekly" });
    expect(search({ add: "budget" })).toEqual({ add: "budget" });
    for (const bad of [{}, { setup: "daily" }, { setup: 2 }, { add: "bill" }, { add: 1 }]) expect(search(bad)).toEqual({});
  });

  it("an unknown address resolves to no page", () => {
    expect(resolve("/no-such-page").at(-1)).not.toMatch(/_app\//);
  });
});
