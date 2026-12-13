import { type QueryClient, infiniteQueryOptions, queryOptions } from "@tanstack/react-query";
import type { Notification, NotificationPage, NotificationSettings, UpdateNotificationSettingsInput } from "@trace/shared/notifications";
import { conflictCurrent } from "@/lib/api-error";
import { api } from "@/lib/api-client";
import { baseOptions, request } from "@/lib/request";

// The inbox, the bell's flag and the switches (ADR 0038, release 1).

/** The inbox, newest first; `fetchNextPage` loads the next 30 by cursor. */
export const notificationsQuery = infiniteQueryOptions({
  queryKey: ["notifications", "list"],
  queryFn: async ({ pageParam }) => request<NotificationPage>(() => api.api.notifications.$get({ query: pageParam ? { cursor: pageParam } : {} })),
  initialPageParam: "",
  getNextPageParam: (last) => last.nextCursor ?? undefined,
});

/** The bell's dot. Home's overview carries the same flag and seeds this; elsewhere it is read once and kept five minutes. */
export const unreadQuery = queryOptions({
  queryKey: ["notifications", "unread"],
  queryFn: async () => request<{ hasUnread: boolean }>(() => api.api.notifications.unread.$get()),
  staleTime: 5 * 60_000,
  refetchOnWindowFocus: true,
});

export const notificationSettingsQuery = queryOptions({
  queryKey: ["notifications", "settings"],
  queryFn: async () => request<NotificationSettings>(() => api.api.notifications.settings.$get()),
});

export const markNotificationRead = (id: string) => request<Notification>(() => api.api.notifications[":id"].read.$post({ param: { id } }), { write: true });
export const markAllNotificationsRead = () => request<{ marked: number }>(() => api.api.notifications["read-all"].$post(), { write: true });
export const removeNotification = (id: string) => request<void>(() => api.api.notifications[":id"].$delete({ param: { id } }), { write: true });

/**
 * Saves switches from the loaded settings' updatedAt. On a "changed on another device" answer the newest settings
 * replace the cached ones, so showing the latest and trying again both start from them.
 */
export async function saveNotificationSettings(queryClient: QueryClient, input: UpdateNotificationSettingsInput): Promise<NotificationSettings> {
  const updatedAt = queryClient.getQueryData<NotificationSettings>(notificationSettingsQuery.queryKey)?.updatedAt;
  try {
    return await request<NotificationSettings>(() => api.api.notifications.settings.$patch({ json: input }, baseOptions(updatedAt ? updatedAt : undefined)), { write: true });
  } catch (error) {
    const latest = conflictCurrent<NotificationSettings>(error);
    if (latest) queryClient.setQueryData(notificationSettingsQuery.queryKey, latest);
    throw error;
  }
}
