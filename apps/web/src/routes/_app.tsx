import { Outlet, createFileRoute, redirect } from "@tanstack/react-router";
import { AppHeader } from "@/components/layout/app-header";
import { sessionQuery } from "@/features/auth/api/session-query";
import { SignOutButton } from "@/features/auth/components/sign-out-button";

// Everything under here needs a session. This guard is for navigation only:
// the API checks the session on every request itself (ADR 0014).
export const Route = createFileRoute("/_app")({
  beforeLoad: async ({ context, location }) => {
    const session = await context.queryClient.ensureQueryData(sessionQuery).catch(() => null);
    if (!session) throw redirect({ to: "/sign-in", search: { redirect: location.href } });
    return { session };
  },
  component: () => (
    <div className="min-h-dvh">
      <AppHeader actions={<SignOutButton />} />
      <Outlet />
    </div>
  ),
});
