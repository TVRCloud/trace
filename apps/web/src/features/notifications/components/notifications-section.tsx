import { useQuery } from "@tanstack/react-query";
import { CardError } from "@/components/feedback/card-error";
import { SkeletonCard } from "@/components/feedback/skeleton-card";
import { Switch } from "@/components/ui/switch";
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
    <section className="flex flex-col gap-4 rounded-lg bg-card p-5 ring-1 ring-line2" aria-labelledby="notifications">
      <div>
        <h2 id="notifications" tabIndex={-1} className="scroll-mt-6 text-headline outline-none">
          Notifications
          {saving ? <Spinner className="ml-2 inline size-3.5 align-middle text-ink2" aria-label="Saving" /> : null}
        </h2>
        <p className="text-footnote text-ink2">What Trace puts in your inbox. Alerts never show amounts in their title.</p>
      </div>
      {query.isError ? (
        <CardError error={query.error} what="load your notification settings" onRetry={() => void query.refetch()} retrying={query.isRefetching} />
      ) : (
        <ul className="flex flex-col divide-y divide-line2">
          {NOTIFICATION_SWITCHES.map(({ kind, label, hint }) => (
            <li key={kind} className="flex items-center gap-3 py-3 first:pt-0 last:pb-0">
              <span className="min-w-0 flex-1">
                <span id={`notify-${kind}`} className="block text-subhead">
                  {label}
                </span>
                <span className="block text-footnote text-ink2">{hint}</span>
              </span>
              <Switch
                checked={query.data.enabled[kind]}
                aria-labelledby={`notify-${kind}`}
                // One save at a time: a tap while one runs is ignored (disabling would drop focus).
                onCheckedChange={(on) => {
                  if (!save.isPending) save.mutate({ enabled: { [kind]: on } });
                }}
              />
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
