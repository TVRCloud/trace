import { createFileRoute } from "@tanstack/react-router";
import { notificationsQuery } from "@/features/notifications/api/notifications-api";
import { NotificationsPage } from "@/features/notifications/components/notifications-page";

export const Route = createFileRoute("/_app/notifications")({
  head: () => ({ meta: [{ title: "Notifications · Trace" }] }),
  loader: ({ context }) => {
    void context.queryClient.prefetchInfiniteQuery(notificationsQuery);
  },
  component: NotificationsPage,
});
