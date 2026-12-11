import { createFileRoute } from "@tanstack/react-router";
import { AuthShell } from "@/features/auth/components/auth-shell";
import { VerifyEmailResult } from "@/features/auth/components/verify-email-result";
import { verifyResult } from "@/features/auth/utils/link-result";

// Where the verification link lands after the API has checked it (ADR 0034):
// nothing on success, ?error=<code> otherwise. Open whether signed in or not.
export const Route = createFileRoute("/verify-email")({
  validateSearch: (search: Record<string, unknown>): { error?: string } => ({
    error: typeof search.error === "string" ? search.error : undefined,
  }),
  head: () => ({ meta: [{ title: "Verify your email · Trace" }] }),
  component: VerifyEmailPage,
});

function VerifyEmailPage() {
  const { error } = Route.useSearch();
  return (
    <AuthShell>
      <VerifyEmailResult result={verifyResult(error)} />
    </AuthShell>
  );
}
