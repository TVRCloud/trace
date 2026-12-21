import { queryOptions } from "@tanstack/react-query";
import { CLIENT_HEADER, formatClient } from "@trace/shared/telemetry";
import type { authClient } from "@/lib/auth-client";
import { claimDevice, endDeviceSession } from "@/lib/device-owner";

// The session lives in TanStack Query so route guards (beforeLoad) and
// components read the same cached value. The API answers from its signed
// cookie cache (~1 ms, ADR 0014), so refetching is cheap.
//
// A plain fetch, not the Better Auth client: the landing page and every route
// guard need this, and importing the client here would put it in the first
// bundle. The client loads with the forms and the app instead.

export type Session = NonNullable<Awaited<ReturnType<typeof authClient.getSession>>["data"]>;

// `fresh` skips the API's signed cookie cache (Better Auth `disableCookieCache`, one D1 read): the cache can show "email not verified" for up to 5 minutes after verifying elsewhere.
async function fetchSession(signal: AbortSignal, fresh: boolean): Promise<Session | null> {
  const res = await fetch(`/api/auth/get-session${fresh ? "?disableCookieCache=true" : ""}`, {
    credentials: "same-origin",
    signal,
    headers: { [CLIENT_HEADER]: formatClient("web", __APP_RELEASE__) },
  });
  if (!res.ok) throw new Error(`Session check failed (${res.status})`);
  const session = (await res.json()) as Session | null;
  // Waiting saves and drafts belong to this person only: someone else signing in wipes them. A session that merely ran out
  // does not, for 72 hours: they stay encrypted for the same owner and go out after the same person signs in again (explicit sign-out
  // and account deletion wipe through claimDevice(null) themselves).
  // Kept data expires 72 h after the session ended (stamped here, checked on every session check).
  if (session) claimDevice(session.user.id);
  else endDeviceSession();
  return session;
}

export const sessionQuery = queryOptions({
  queryKey: ["session"],
  queryFn: ({ signal }) => fetchSession(signal, false),
  staleTime: 60_000,
  retry: false,
});

/** The same session read straight from the database, for when the person says something changed (verified their email). */
export const freshSessionQuery = queryOptions({
  queryKey: ["session"],
  queryFn: ({ signal }) => fetchSession(signal, true),
  staleTime: 0,
  retry: false,
});
