import { createFileRoute } from "@tanstack/react-router";
import { VerifyEmailBanner } from "@/features/auth/components/verify-email-banner";
import { NotificationsSection } from "@/features/notifications/components/notifications-section";
import { SettingsPage } from "@/features/settings/components/settings-page";

export const Route = createFileRoute("/_app/settings")({
  head: () => ({ meta: [{ title: "Settings · Trace" }] }),
  component: SettingsRoute,
});

// Composes the auth feature's verify-email card and the notification switches into Settings (features don't import each other).
function SettingsRoute() {
  return <SettingsPage notice={<VerifyEmailBanner />} notifications={<NotificationsSection />} />;
}
