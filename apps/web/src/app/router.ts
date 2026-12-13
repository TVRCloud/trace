import { createRouter, lazyRouteComponent } from "@tanstack/react-router";
import { routeTree } from "../routeTree.gen";
import { UpdateFallback } from "@/components/feedback/update-fallback";
import { queryClient } from "@/lib/query-client";
import { CHUNK_RELOAD_KEY, importOrReload } from "@/utils/chunk-reload";

export const router = createRouter({
  routeTree,
  context: { queryClient },
  // Start loading a route's code and data when its link is hovered or focused.
  defaultPreload: "intent",
  // Loaders hand data to TanStack Query, which owns caching.
  defaultPreloadStaleTime: 0,
  scrollRestoration: true,
  // A crashed page or failed loader shows this and is reported (ADR 0019).
  // Loaded only when needed, so it never weighs on the first screen.
  defaultErrorComponent: lazyRouteComponent(() => importOrReload(() => import("@/components/feedback/route-error"), { RouteError: UpdateFallback }), "RouteError"),
  // An unknown address: a page that says so, with a way home (states.md section 3).
  defaultNotFoundComponent: lazyRouteComponent(() => importOrReload(() => import("@/components/feedback/route-not-found"), { RouteNotFound: UpdateFallback }), "RouteNotFound"),
});

// A page loaded: a later "new version" error may reload once again (route-error.tsx).
// Never cleared by a page that failed, or a broken deploy would reload forever.
router.subscribe("onResolved", () => {
  if (router.state.matches.some((m) => m.status === "error")) return;
  try {
    sessionStorage.removeItem(CHUNK_RELOAD_KEY);
  } catch {
    // Storage blocked: route-error never set the flag either.
  }
});

declare module "@tanstack/react-router" {
  interface Register {
    router: typeof router;
  }
}
