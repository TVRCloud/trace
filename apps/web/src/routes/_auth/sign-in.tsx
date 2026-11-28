import { createFileRoute } from "@tanstack/react-router";
import { AuthHeading } from "@/features/auth/components/auth-heading";
import { AuthModeSwitch } from "@/features/auth/components/auth-mode-switch";
import { SignInForm } from "@/features/auth/components/sign-in-form";

export const Route = createFileRoute("/_auth/sign-in")({
  head: () => ({ meta: [{ title: "Sign in · Trace" }] }),
  component: SignInPage,
});

function SignInPage() {
  const { redirect } = Route.useSearch();
  return (
    <>
      <AuthHeading title="Welcome back" subtitle="Sign in to see where your money went." />
      <div className="mb-8">
        <AuthModeSwitch mode="sign-in" redirect={redirect} />
      </div>
      <SignInForm redirect={redirect} />
    </>
  );
}
