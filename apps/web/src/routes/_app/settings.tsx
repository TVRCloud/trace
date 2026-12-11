import { createFileRoute } from "@tanstack/react-router";
import { VerifyEmailBanner } from "@/features/auth/components/verify-email-banner";
import { SettingsPage } from "@/features/settings/components/settings-page";

export const Route = createFileRoute("/_app/settings")({
  head: () => ({ meta: [{ title: "Settings · Trace" }] }),
  component: SettingsRoute,
});

// Composes the auth feature's verify-email card into Settings (features don't import each other).
function SettingsRoute() {
  return <SettingsPage notice={<VerifyEmailBanner />} />;
}
