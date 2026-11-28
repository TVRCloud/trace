import { Outlet, createFileRoute, redirect } from "@tanstack/react-router";
import { AppShell } from "@/components/layout/app-shell";
import { sessionQuery } from "@/features/auth/api/session-query";
import { useSignOut } from "@/features/auth/hooks/use-sign-out";
import { NewEntryPanel } from "@/features/entry/components/new-entry-panel";

// Everything under here needs a session. This guard is for navigation only:
// the API checks the session on every request itself (ADR 0014).
export const Route = createFileRoute("/_app")({
  beforeLoad: async ({ context, location }) => {
    const session = await context.queryClient.ensureQueryData(sessionQuery).catch(() => null);
    if (!session) throw redirect({ to: "/sign-in", search: { redirect: location.href } });
    return { session };
  },
  component: SignedInLayout,
});

// Composes the shared shell with the features it needs (sign-out, New entry).
function SignedInLayout() {
  const { session } = Route.useRouteContext();
  const { signOut, pending } = useSignOut();
  return (
    <AppShell
      user={{ name: session.user.name, email: session.user.email, role: (session.user as { role?: string }).role }}
      signOut={signOut}
      signingOut={pending}
      newEntry={<NewEntryPanel />}
    >
      <Outlet />
    </AppShell>
  );
}
