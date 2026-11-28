import { queryOptions } from "@tanstack/react-query";
import { CLIENT_HEADER, formatClient } from "@trace/shared/telemetry";
import type { authClient } from "@/lib/auth-client";

// The session lives in TanStack Query so route guards (beforeLoad) and
// components read the same cached value. The API answers from its signed
// cookie cache (~1 ms, ADR 0014), so refetching is cheap.
//
// A plain fetch, not the Better Auth client: the landing page and every route
// guard need this, and importing the client here would put it in the first
// bundle. The client loads with the forms and the app instead.

export type Session = NonNullable<Awaited<ReturnType<typeof authClient.getSession>>["data"]>;

export const sessionQuery = queryOptions({
  queryKey: ["session"],
  queryFn: async ({ signal }): Promise<Session | null> => {
    const res = await fetch("/api/auth/get-session", {
      credentials: "same-origin",
      signal,
      headers: { [CLIENT_HEADER]: formatClient("web", __APP_RELEASE__) },
    });
    if (!res.ok) throw new Error(`Session check failed (${res.status})`);
    return (await res.json()) as Session | null;
  },
  staleTime: 60_000,
  retry: false,
});
