import { useQuery } from "@tanstack/react-query";
import { CardError } from "@/components/feedback/card-error";
import { SkeletonCard } from "@/components/feedback/skeleton-card";
import { SettingsGroup } from "@/components/layout/settings-group";
import { SwitchRow } from "@/components/ui/switch-row";
import { Spinner } from "@/components/ui/spinner";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { notificationSettingsQuery } from "../api/notifications-api";
import { useSaveNotificationSettings } from "../hooks/use-save-notification-settings";
import { NOTIFICATION_SWITCHES } from "../utils/notification-switches";

/**
 * Settings, Notifications (ADR 0038): a switch per kind, each saved on change with X-Base-Updated-At. A kind switched
 * off is not made at all, so it never reaches the inbox. Quiet hours and Show amounts belong to push (release 2) and
 * are not shown yet. If the switches did not load, the card says so with Retry rather than showing defaults.
 */
export function NotificationsSection() {
  const query = useQuery(notificationSettingsQuery);
  const save = useSaveNotificationSettings();
  const saving = useDelayedLoading(save.isPending);

  if (query.isPending) return <SkeletonCard label="Loading notification settings" lines={4} />;
  return (
    <SettingsGroup id="notifications" title="Notifications" count={saving ? <Spinner className="size-3.5 text-ink2" aria-label="Saving" /> : undefined}>
      <p className="px-5 pb-3 text-footnote text-ink2">What Trace puts in your inbox. Alerts never show amounts in their title.</p>
      <div className="px-5 pb-5">
        {query.isError ? (
          <CardError error={query.error} what="load your notification settings" onRetry={() => void query.refetch()} retrying={query.isRefetching} />
        ) : (
          <ul className="flex flex-col divide-y divide-line2">
            {NOTIFICATION_SWITCHES.map(({ kind, label, hint }) => (
              <li key={kind} className="py-3 first:pt-0 last:pb-0">
                <SwitchRow
                  label={label}
                  hint={hint}
                  checked={query.data.enabled[kind]}
                  // One save at a time: a tap while one runs is ignored (disabling would drop focus).
                  onChange={(on) => {
                    if (!save.isPending) save.mutate({ enabled: { [kind]: on } });
                  }}
                />
              </li>
            ))}
          </ul>
        )}
      </div>
    </SettingsGroup>
  );
}
