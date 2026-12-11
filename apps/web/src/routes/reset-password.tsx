import { createFileRoute } from "@tanstack/react-router";
import { AuthShell } from "@/features/auth/components/auth-shell";
import { ResetPasswordForm } from "@/features/auth/components/reset-password-form";
import { resetToken } from "@/features/auth/utils/link-result";

// The link in the reset email (ADR 0034). Not under _auth: someone who is
// still signed in somewhere must be able to open it too.
export const Route = createFileRoute("/reset-password")({
  validateSearch: (search: Record<string, unknown>): { token?: string } => ({
    token: typeof search.token === "string" ? search.token : undefined,
  }),
  head: () => ({ meta: [{ title: "Choose a new password · Trace" }, { name: "referrer", content: "no-referrer" }] }),
  component: ResetPasswordPage,
});

function ResetPasswordPage() {
  const { token } = Route.useSearch();
  return (
    <AuthShell>
      <ResetPasswordForm token={resetToken(token)} />
    </AuthShell>
  );
}
