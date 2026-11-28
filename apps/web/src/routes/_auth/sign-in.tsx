import { createFileRoute } from "@tanstack/react-router";
import { AuthHeading } from "@/features/auth/auth-shell";
import { SignInForm } from "@/features/auth/sign-in-form";

export const Route = createFileRoute("/_auth/sign-in")({
  head: () => ({ meta: [{ title: "Sign in · Trace" }] }),
  component: SignInPage,
});

function SignInPage() {
  const { redirect } = Route.useSearch();
  return (
    <>
      <AuthHeading title="Welcome back" subtitle="Sign in to see where your money went." />
      <SignInForm redirect={redirect} />
    </>
  );
}
