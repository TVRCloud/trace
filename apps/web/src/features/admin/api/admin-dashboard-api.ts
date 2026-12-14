import { queryOptions } from "@tanstack/react-query";
import type { AdminDashboard, AdminQueue, AnnouncementDetail, AnnouncementPreview } from "@trace/shared/admin-dashboard";
import { api } from "@/lib/api-client";
import { request } from "@/lib/request";

// The dashboard, delivery queue, message detail and send preview (ADR 0021, ADR 0038). The shapes come from
// `@trace/shared/admin-dashboard`, the same ones the API returns.

export type PreviewInput = { audience: "all" | "users"; userIds?: string[]; urgent: boolean };

export const dashboardQuery = queryOptions({
  queryKey: ["admin", "dashboard"],
  queryFn: () => request<AdminDashboard>(() => api.api.admin.dashboard.$get()),
  staleTime: 30_000,
  retry: false,
});

/** The delivery queue; refreshed every 30 seconds while the tab is showing (TanStack pauses it in the background). */
export const queueQuery = queryOptions({
  queryKey: ["admin", "queue"],
  queryFn: () => request<AdminQueue>(() => api.api.admin.notifications.queue.$get()),
  staleTime: 10_000,
  refetchInterval: 30_000,
  refetchIntervalInBackground: false,
  retry: false,
});

/** One sent message with its funnel and a page of people; `cursor` continues the people. */
export const announcementDetailQuery = (id: string, cursor?: string) =>
  queryOptions({
    queryKey: ["admin", "announcements", "detail", id, cursor ?? "first"],
    queryFn: () => request<AnnouncementDetail>(() => api.api.admin.announcements[":id"].$get({ param: { id }, query: cursor ? { cursor } : {} })),
    staleTime: 15_000,
    retry: false,
  });

/** What sending this would do, without sending it. A read in effect (nothing is written), so it is safe to repeat. */
export const sendPreviewQuery = (input: PreviewInput) =>
  queryOptions({
    queryKey: ["admin", "announcements", "preview", input.audience, input.urgent, input.userIds?.join(",") ?? ""],
    queryFn: () => request<AnnouncementPreview>(() => api.api.admin.announcements.preview.$post({ json: input })),
    staleTime: 10_000,
    retry: false,
  });
