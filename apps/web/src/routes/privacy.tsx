import { createFileRoute } from "@tanstack/react-router";
import { PrivacyPolicyPage } from "@/features/legal/components/privacy-policy-page";

export const Route = createFileRoute("/privacy")({
  head: () => ({ meta: [{ title: "Privacy policy · Trace" }] }),
  component: PrivacyPolicyPage,
});
