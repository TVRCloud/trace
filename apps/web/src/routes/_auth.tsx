import { Outlet, createFileRoute, redirect } from "@tanstack/react-router";
import { AuthShell } from "@/features/auth/auth-shell";
import { safeRedirect } from "@/features/auth/redirect";
import { sessionQuery } from "@/features/auth/session";

// Sign-in and sign-up. Already signed in? Go straight to the app.
export const Route = createFileRoute("/_auth")({
  validateSearch: (search: Record<string, unknown>): { redirect?: string } => ({
    redirect: typeof search.redirect === "string" ? search.redirect : undefined,
  }),
  beforeLoad: async ({ context, search }) => {
    const session = await context.queryClient.ensureQueryData(sessionQuery).catch(() => null);
    if (session) throw redirect({ href: safeRedirect(search.redirect) });
  },
  component: () => (
    <AuthShell>
      <Outlet />
    </AuthShell>
  ),
});
