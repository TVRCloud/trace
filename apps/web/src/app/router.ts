import { createRouter } from "@tanstack/react-router";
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
});

declare module "@tanstack/react-router" {
  interface Register {
    router: typeof router;
  }
}
