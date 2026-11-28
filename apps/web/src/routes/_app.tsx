import { useQuery } from "@tanstack/react-query";
import { Outlet, createFileRoute, redirect } from "@tanstack/react-router";
import { AppShell } from "@/components/layout/app-shell";
import { sessionQuery } from "@/features/auth/api/session-query";
import { useSignOut } from "@/features/auth/hooks/use-sign-out";
import { NewEntryPanel } from "@/features/transactions/components/new-entry-panel";
import { reviewCountsQuery } from "@/features/review/api/review-api";
import { settingsQuery } from "@/lib/settings";

// Everything under here needs a session. This guard is for navigation only:
// the API checks the session on every request itself (ADR 0014).
export const Route = createFileRoute("/_app")({
  beforeLoad: async ({ context, location }) => {
    const session = await context.queryClient.ensureQueryData(sessionQuery).catch(() => null);
    if (!session) throw redirect({ to: "/sign-in", search: { redirect: location.href } });
    // Settings set the currency every amount shows in; fetched alongside the page's own data.
    void context.queryClient.prefetchQuery(settingsQuery);
    return { session };
  },
  component: SignedInLayout,
});

// Composes the shared shell with the features it needs (sign-out, New entry).
function SignedInLayout() {
  const { session } = Route.useRouteContext();
  const { signOut, pending } = useSignOut();
  const counts = useQuery(reviewCountsQuery).data;
  return (
    <AppShell
      user={{ name: session.user.name, email: session.user.email, role: (session.user as { role?: string }).role }}
      signOut={signOut}
      signingOut={pending}
      reviewCount={counts ? counts.needsReview + counts.couldntMatch : 0}
      newEntry={(close) => <NewEntryPanel onDone={close} />}
    >
      <Outlet />
    </AppShell>
  );
}
