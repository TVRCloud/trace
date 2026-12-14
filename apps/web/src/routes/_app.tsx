import { useQuery } from "@tanstack/react-query";
import { isAdminRole } from "@trace/shared/admin";
import { Navigate, Outlet, createFileRoute, redirect } from "@tanstack/react-router";
import { showAdmin } from "@/components/navigation/nav-items";
import { AppShell } from "@/components/layout/app-shell";
import { type Session, sessionQuery } from "@/features/auth/api/session-query";
import { SignOutConfirm } from "@/features/auth/components/sign-out-confirm";
import { useSignOut } from "@/features/auth/hooks/use-sign-out";
import { NewEntryPanel } from "@/features/transactions/components/new-entry-panel";
import { adminMeQuery } from "@/features/admin/api/admin-api";
import { overviewQuery } from "@/features/overview/api/overview-api";
import { useHasUnread } from "@/features/notifications/hooks/use-has-unread";
import { reviewCountsQuery } from "@/features/review/api/review-api";
import { markUnreachable } from "@/lib/connection";
import { settingsQuery } from "@/lib/settings";

// Everything under here needs a session. This guard is for navigation only:
// the API checks the session on every request itself (ADR 0014).
// Only a real "no session" answer goes to sign-in. When the check itself
// fails (offline, a server blip), the shell still shows with what is cached,
// and each page says what didn't load (states.md section 4: never blank).
export const Route = createFileRoute("/_app")({
  beforeLoad: async ({ context, location }) => {
    let session: Session | null | undefined;
    try {
      session = await context.queryClient.ensureQueryData(sessionQuery);
    } catch (error) {
      if (error instanceof TypeError) markUnreachable();
      session = undefined;
    }
    if (session === null) throw redirect({ to: "/sign-in", search: { redirect: location.href } });
    // Settings set the currency every amount shows in; fetched alongside the page's own data.
    void context.queryClient.prefetchQuery(settingsQuery);
    return { session: session ?? null };
  },
  component: SignedInLayout,
});

// Composes the shared shell with the features it needs (sign-out, New entry).
function SignedInLayout() {
  const context = Route.useRouteContext();
  const live = useQuery(sessionQuery);
  const out = useSignOut();
  const counts = useQuery(reviewCountsQuery).data;
  // Home's overview carries the bell's flag; this only reads the cache (enabled: false), the page loads it.
  const overview = useQuery({ ...overviewQuery, enabled: false });
  const hasUnread = useHasUnread({ fromOverview: overview.data?.hasUnread, overviewFetching: overview.isFetching });
  // /api/admin/me (cached 30 s; null on a 403) shows the Admin group even when the session's cached role is stale, and says which admin pages they may open.
  const admin = useQuery(adminMeQuery);
  // Signed out elsewhere and the check now says so: go to sign-in.
  if (live.data === null) return <Navigate to="/sign-in" search={{ redirect: window.location.pathname }} />;
  const session = live.data ?? context.session;
  const user = session?.user;
  return (
    <AppShell
      user={{ name: user?.name ?? "", email: user?.email ?? "", role: (user as { role?: string } | undefined)?.role }}
      signOut={out.signOut}
      signingOut={out.pending}
      hasUnread={hasUnread}
      adminPermissions={admin.data?.permissions}
      isAdmin={showAdmin(isAdminRole((user as { role?: string } | undefined)?.role), admin.data)}
      reviewCount={counts ? counts.needsReview + counts.couldntMatch : 0}
      newEntry={(close, intent) => <NewEntryPanel onDone={close} intent={intent} />}
    >
      <Outlet />
      <SignOutConfirm
        open={out.confirming}
        waiting={out.waiting}
        sending={out.sending}
        signingOut={out.pending}
        problem={out.leftOver}
        onSendNow={() => void out.sendNow()}
        onSignOutAnyway={() => void out.signOutAnyway()}
        onCancel={out.cancel}
      />
    </AppShell>
  );
}
