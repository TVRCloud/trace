import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { RouterProvider, createMemoryHistory, createRouter, isRedirect } from "@tanstack/react-router";
import { renderToString } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";

// Route smoke test: every signed-in page renders on the server with a signed-in
// session and an empty API, without throwing, and shows its main heading. Pages
// render their first (loading) state: nothing here waits on data. This is the gate
// for the navigation change: a renamed page keeps its heading and its old address.

vi.stubGlobal("window", { location: { origin: "http://localhost", pathname: "/" }, addEventListener: () => {}, removeEventListener: () => {}, matchMedia: () => ({ matches: false, addEventListener: () => {}, removeEventListener: () => {} }) });
const session = { user: { id: "u1", name: "Asha", email: "asha@example.com", role: "admin" }, session: { id: "s1" } };
vi.stubGlobal(
  "fetch",
  vi.fn(async (input: RequestInfo | URL) => {
    const url = String(input instanceof Request ? input.url : input);
    if (url.includes("/api/auth/get-session")) return Response.json(session);
    return Response.json({ code: "unavailable", message: "Down for the test" }, { status: 503 });
  }),
);
const { routeTree } = await import("../routeTree.gen");

async function render(path: string): Promise<string> {
  const queryClient = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const router = createRouter({ routeTree, context: { queryClient }, history: createMemoryHistory({ initialEntries: [path] }) });
  await router.load();
  return renderToString(
    <QueryClientProvider client={queryClient}>
      <RouterProvider router={router} />
    </QueryClientProvider>,
  );
}

// path, the page title (every route sets one), and whether the first render has an h1.
const PAGES: [string, string, boolean][] = [
  ["/get-app", "Get the Android app · Trace", false],
  ["/overview", "Home · Trace", true],
  ["/transactions", "Transactions · Trace", true],
  ["/accounts", "Accounts · Trace", true],
  ["/accounts/cards", "Credit cards · Trace", true],
  ["/categories", "Categories · Trace", true],
  ["/plan", "Plan · Trace", true],
  ["/plan/trends", "Trends · Trace", true],
  ["/weekly-review", "Weekly recap · Trace", true],
  ["/recurring", "Bills · Trace", false],
  ["/review", "Review · Trace", true],
  ["/notifications", "Notifications · Trace", true],
  ["/settings", "Settings · Trace", false],
  ["/admin", "Admin · Trace", false],
  ["/admin/users", "Users · Admin · Trace", false],
  ["/admin/activity", "Activity · Admin · Trace", false],
  ["/admin/controls", "App controls · Admin · Trace", false],
  ["/admin/unmatched", "Unmatched messages · Admin · Trace", false],
  ["/admin/messages", "Messages · Admin · Trace", false],
  // Users > Send message opens Messages with a person to choose.
  ["/admin/messages?to=asha%40example.com", "Messages · Admin · Trace", false],
  // The Delivery queue tab and a chosen sent message live in the address.
  ["/admin/messages?tab=queue", "Messages · Admin · Trace", false],
  ["/admin/messages?id=0190-abc", "Messages · Admin · Trace", false],
];

describe("route smoke", () => {
  it.each(PAGES)("%s renders", async (path, title, hasHeading) => {
    const html = await render(path);
    // renderToString swallows a render error and leaves a client-render marker. A lazy chunk (the
    // toaster) only suspends and a browser-only store has no server snapshot; any other message is a page that threw.
    const errors = [...html.matchAll(/data-msg="([^"]*)"/g)].map((m) => m[1] ?? "").filter((m) => !/Suspense|suspended|getServerSnapshot/i.test(m));
    expect(errors).toEqual([]);
    expect(html).toContain(`<title>${title}</title>`);
    if (hasHeading) expect(html).toMatch(/<h1[^>]*>/);
    // Headings never skip a level going down: h1, then h2, then h3 (a jump back up is fine).
    const levels = [...html.matchAll(/<h([1-6])[\s>]/g)].map((m) => Number(m[1]));
    levels.forEach((level, i) => expect(level - (levels[i - 1] ?? 0)).toBeLessThanOrEqual(1));
  });

  // Old addresses end on the page that took over (wave 2.7): each redirect route throws a redirect to it.
  it.each([
    ["/budgets", "/plan"],
    ["/plan/budgets", "/plan"],
    ["/credit-cards", "/accounts/cards"],
    ["/plan/credit-cards", "/accounts/cards"],
  ])("%s redirects to %s", async (path, target) => {
    const router = createRouter({ routeTree, context: { queryClient: new QueryClient() }, history: createMemoryHistory({ initialEntries: [path] }) });
    const route = router.matchRoutes(path).at(-1)?.routeId;
    const beforeLoad = router.routesById[route as keyof typeof router.routesById].options.beforeLoad as () => void;
    let thrown: unknown;
    try {
      beforeLoad();
    } catch (e) {
      thrown = e;
    }
    expect(isRedirect(thrown) && thrown.options.to).toBe(target);
  });
});

describe("page header", () => {
  it.each([
    ["/plan/trends", "Back to Plan"],
    ["/accounts/cards", "Back to Accounts"],
  ])("%s has a leading back link", async (path, label) => {
    const html = await render(path);
    expect(html.indexOf(`aria-label="${label}"`)).toBeGreaterThan(-1);
    expect(html.indexOf(`aria-label="${label}"`)).toBeLessThan(html.indexOf("<h1"));
  });
  it("has the bell in the header, without a dot until something is unread, and a menu button for phones", async () => {
    const html = await render("/overview");
    expect(html).toContain('aria-label="Notifications"');
    expect(html).toContain('aria-label="Open menu"');
    expect(html).not.toContain("Notifications, unread");
    expect(html).not.toContain('data-testid="unread-dot"');
  });
});

describe("app shell", () => {
  it("lists the sidebar groups and pages, and a closed Admin section for an admin", async () => {
    const html = await render("/overview");
    for (const label of ["Menu", "More", "Account", "Admin"]) expect(html).toContain(`aria-label="${label}"`);
    for (const page of ["Home", "Transactions", "Review", "Bills", "Plan", "Trends", "Weekly recap", "Cards", "Notifications", "Settings"]) expect(html).toContain(page);
    expect(html).toContain('aria-expanded="false"');
    expect(html).toContain("New entry");
    expect(html).toContain("Search");
  });
  it("has the admin pages in the main sidebar and no menu of its own inside the console", async () => {
    const html = await render("/admin/users");
    expect(html).not.toContain('aria-label="Admin"><ul');
    expect(html).toContain('aria-expanded="true"');
    for (const href of ["/admin", "/admin/users", "/admin/activity", "/admin/controls", "/admin/unmatched"]) expect(html).toContain(`href="${href}"`);
  });
});

describe("hide balance eye", () => {
  // Home keeps its eye in the Net worth panel (Home redesign), which draws once the data is in; the others have it in the page header.
  it.each(["/transactions", "/accounts", "/accounts/cards", "/plan", "/plan/trends", "/weekly-review", "/recurring", "/review"])("%s has it beside the bell", async (path) => {
    const html = await render(path);
    expect(html).toContain('aria-label="Hide balance"');
    expect(html.indexOf('aria-label="Hide balance"')).toBeLessThan(html.indexOf('aria-label="Notifications"'));
  });
  it.each(["/settings", "/notifications", "/categories", "/admin/users"])("%s does not", async (path) => {
    expect(await render(path)).not.toContain('aria-label="Hide balance"');
  });
});
