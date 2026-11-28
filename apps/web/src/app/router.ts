import { createRouter, lazyRouteComponent } from "@tanstack/react-router";
import { routeTree } from "../routeTree.gen";
import { queryClient } from "@/lib/query-client";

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
  defaultErrorComponent: lazyRouteComponent(() => import("@/components/feedback/route-error"), "RouteError"),
});

declare module "@tanstack/react-router" {
  interface Register {
    router: typeof router;
  }
}
