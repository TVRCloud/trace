import { createFileRoute } from "@tanstack/react-router";
import { AuthHeading } from "@/features/auth/components/auth-heading";
import { ForgotPasswordForm } from "@/features/auth/components/forgot-password-form";

export const Route = createFileRoute("/_auth/forgot-password")({
  head: () => ({ meta: [{ title: "Reset your password · Trace" }] }),
  component: ForgotPasswordPage,
});

function ForgotPasswordPage() {
  return (
    <>
      <AuthHeading title="Reset your password" subtitle="Enter the email you sign in with. We'll send you a link to choose a new password." />
      <ForgotPasswordForm />
    </>
  );
}
