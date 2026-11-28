import type { QueryClient } from "@tanstack/react-query";
import { reporter } from "@/lib/telemetry/reporter";
import type { router as appRouter } from "./router";

type SessionLike = { user?: { id?: string } } | null | undefined;

/**
 * Ties the error reporter to the app (ADR 0019): the signed-in user's id
 * (from the session query, never email or name), the current route, and a
 * breadcrumb per navigation, so a report says who, where and how they got there.
 */
export function bindTelemetry(queryClient: QueryClient, router: typeof appRouter) {
  let userId: string | null = null;
  const syncUser = () => {
    const session = queryClient.getQueryData<SessionLike>(["session"]);
    const next = session?.user?.id ?? null;
    if (next !== userId) {
      userId = next;
      reporter.setUser(next);
    }
  };
  syncUser();
  queryClient.getQueryCache().subscribe((event) => {
    if (event.query.queryKey[0] === "session") syncUser();
  });
  router.subscribe("onResolved", ({ toLocation }) => {
    reporter.setRoute(toLocation.pathname);
    reporter.breadcrumb("navigation", { to: toLocation.pathname });
  });
}
