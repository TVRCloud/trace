import { queryOptions } from "@tanstack/react-query";
import { CLIENT_HEADER, formatClient } from "@trace/shared/telemetry";
import type { authClient } from "@/lib/auth-client";
import { claimDevice } from "@/lib/device-owner";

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
    const session = (await res.json()) as Session | null;
    // Waiting saves and drafts belong to this person only: nobody signed in, or someone else, wipes them.
    claimDevice(session?.user.id ?? null);
    return session;
  },
  staleTime: 60_000,
  retry: false,
});
