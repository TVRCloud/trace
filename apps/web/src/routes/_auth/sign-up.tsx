import { createFileRoute } from "@tanstack/react-router";
import { AuthHeading } from "@/features/auth/components/auth-heading";
import { AuthModeSwitch } from "@/features/auth/components/auth-mode-switch";
import { SignUpForm } from "@/features/auth/components/sign-up-form";

export const Route = createFileRoute("/_auth/sign-up")({
  head: () => ({ meta: [{ title: "Create your account · Trace" }] }),
  component: SignUpPage,
});

function SignUpPage() {
  const { redirect } = Route.useSearch();
  return (
    <>
      <AuthHeading title="Create your account" subtitle="Free, private, and ready in a minute." />
      <div className="mb-8">
        <AuthModeSwitch mode="sign-up" redirect={redirect} />
      </div>
      <SignUpForm redirect={redirect} />
    </>
  );
}
