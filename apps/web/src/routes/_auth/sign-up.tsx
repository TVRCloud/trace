import { createFileRoute } from "@tanstack/react-router";
import { AuthHeading } from "@/features/auth/auth-shell";
import { SignUpForm } from "@/features/auth/sign-up-form";

export const Route = createFileRoute("/_auth/sign-up")({
  head: () => ({ meta: [{ title: "Create your account · Trace" }] }),
  component: SignUpPage,
});

function SignUpPage() {
  const { redirect } = Route.useSearch();
  return (
    <>
      <AuthHeading title="Create your account" subtitle="Free, private, and ready in a minute." />
      <SignUpForm redirect={redirect} />
    </>
  );
}
