import { infiniteQueryOptions, queryOptions } from "@tanstack/react-query";
import type { AdminPermission } from "@trace/shared/admin";
import type { AnnouncementStatus } from "../utils/delivery";
import type { Cursor } from "../utils/table";
import type { AppConfig, AppControlKey } from "@trace/shared/app-config";
import type { CaptureReason } from "@trace/shared/captures";
import type { AuditAction } from "@trace/shared/admin";
import { ok } from "@/lib/api-error";
import { api } from "@/lib/api-client";
import { request } from "@/lib/request";

// The admin area's API calls (ADR 0021). The server checks everything; the
// client only uses the answers to decide what to show.

export type AdminMe = { userId: string; role: string; permissions: AdminPermission[] };
export type AdminConfig = { config: AppConfig; meta: Partial<Record<AppControlKey, { updatedAt: number; updatedBy: string | null }>> };
export type AuditEntry = {
  id: string;
  action: string;
  target: string | null;
  before: unknown;
  after: unknown;
  actor: { id: string; name: string } | null;
  requestId: string | null;
  createdAt: number;
};

/** The admin's access; null when the server says no (401/403), so the page shows "no access". */
export const adminMeQuery = queryOptions({
  queryKey: ["admin", "me"],
  queryFn: async (): Promise<AdminMe | null> => {
    const res = await api.api.admin.me.$get();
    if (res.status === 401 || res.status === 403) return null;
    return ok<AdminMe>(res);
  },
  staleTime: 30_000,
  retry: false,
});

export const adminConfigQuery = queryOptions({
  queryKey: ["admin", "config"],
  queryFn: async () => request<AdminConfig>(() => api.api.admin.config.$get()),
  staleTime: 15_000,
  retry: false,
});

export type AuditFilters = { action: AuditAction | ""; /** A person's id, "none" for the system, or "" for anyone. */ actor: string };
export type AuditPage = { entries: AuditEntry[]; nextBefore: number | null; nextBeforeId: string | null };

const auditQueryParams = (limit: number, { action, actor }: AuditFilters, cursor?: Cursor) => ({
  limit: String(limit),
  ...(action ? { action } : {}),
  ...(actor ? { actor } : {}),
  ...(cursor ? { before: String(cursor.before), beforeId: cursor.id } : {}),
});

/** The newest entries, optionally only one action ("config.change") or person; the server filters, so a filter is never limited to what is loaded. */
export const adminAuditQuery = (filters: AuditFilters = { action: "", actor: "" }, limit = 50) =>
  queryOptions({
    queryKey: ["admin", "audit", filters.action, filters.actor, limit],
    queryFn: async () => request<AuditPage>(() => api.api.admin.audit.$get({ query: auditQueryParams(limit, filters) })),
    staleTime: 15_000,
    retry: false,
  });

/** The activity log, 50 at a time, older entries on "Load older", under the same server filters. */
export const adminAuditInfiniteQuery = (filters: AuditFilters) =>
  infiniteQueryOptions({
    queryKey: ["admin", "audit", "infinite", filters.action, filters.actor],
    queryFn: async ({ pageParam }) => request<AuditPage>(() => api.api.admin.audit.$get({ query: auditQueryParams(50, filters, pageParam) })),
    initialPageParam: undefined as Cursor | undefined,
    getNextPageParam: (last): Cursor | undefined => (last.nextBefore !== null && last.nextBeforeId !== null ? { before: last.nextBefore, id: last.nextBeforeId } : undefined),
    staleTime: 15_000,
    retry: false,
  });

export type AdminUser = {
  id: string;
  name: string;
  email: string;
  role: string;
  emailVerified: boolean;
  createdAt: number;
  lastActiveAt: number | null;
};

export const USERS_PAGE = 25;

/** One page of users (newest first, `limit` at a time). The key carries the search and the limit, so an old answer never lands on a newer search. */
export const adminUsersQuery = (q: string, cursor?: Cursor, limit = USERS_PAGE) =>
  queryOptions({
    queryKey: ["admin", "users", q, cursor ? `${cursor.before}:${cursor.id}` : "latest", limit],
    queryFn: async () =>
      request<{ users: AdminUser[]; nextBefore: number | null; nextBeforeId: string | null; total: number }>(() =>
        api.api.admin.users.$get({ query: { limit: String(limit), ...(q ? { q } : {}), ...(cursor ? { before: String(cursor.before), beforeId: cursor.id } : {}) } }),
      ),
    staleTime: 30_000,
    retry: false,
  });

export async function saveAppControl(key: AppControlKey, value: unknown, expectedUpdatedAt: number | null) {
  return request<{ key: string; value: unknown; updatedAt: number }>(
    // Not retried by itself: the version check would turn a landed retry into a false conflict.
    () => api.api.admin.config[":key"].$put({ param: { key }, json: { value, expectedUpdatedAt } }),
  );
}

/** One outline of a bank message the parsers could not use (ADR 0030): anonymised, never the message itself. */
export type CaptureFormat = {
  id: string;
  reason: string;
  sender: string;
  channel: string;
  parserId: string;
  parserVersion: number;
  format: string;
  count: number;
  firstSeenAt: number;
  lastSeenAt: number;
};

export type CaptureFormatFilters = { reason: CaptureReason | ""; sender: string };

export const captureFormatsQuery = ({ reason, sender }: CaptureFormatFilters) =>
  queryOptions({
    queryKey: ["admin", "capture-formats", reason, sender],
    queryFn: async () =>
      request<{ formats: CaptureFormat[] }>(() =>
        api.api.admin["capture-formats"].$get({ query: { limit: "200", ...(reason ? { reason } : {}), ...(sender ? { sender } : {}) } }),
      ),
    staleTime: 15_000,
    retry: false,
  });

/** The same list as a CSV file: the same URL with download=csv (cookies go with it). */
export async function downloadCaptureFormatsCsv({ reason, sender }: CaptureFormatFilters): Promise<void> {
  const res = await api.api.admin["capture-formats"].$get({ query: { limit: "500", download: "csv", ...(reason ? { reason } : {}), ...(sender ? { sender } : {}) } });
  if (!res.ok) await ok(res);
  const url = URL.createObjectURL(await res.blob());
  const link = document.createElement("a");
  link.href = url;
  link.download = "unmatched-messages.csv";
  link.click();
  URL.revokeObjectURL(url);
}

/** A message sent to users from the admin area (ADR 0038): what it said, to whom, and how many have read it. */
export type Announcement = {
  id: string;
  title: string;
  body: string;
  link: string | null;
  audience: "all" | "users";
  urgent: boolean;
  status: AnnouncementStatus;
  recipients: number;
  readCount: number;
  createdAt: number;
  createdBy: { id: string; name: string; email: string } | null;
};

export type CreateAnnouncementInput = { title: string; body: string; link: string | null; audience: "all" | "users"; urgent?: boolean; userIds?: string[] };

/** Sent messages, newest first; `fetchNextPage` loads the next by cursor. */
export const announcementsQuery = infiniteQueryOptions({
  queryKey: ["admin", "announcements", "list"],
  queryFn: async ({ pageParam }) =>
    request<{ items: Announcement[]; nextCursor: string | null }>(() => api.api.admin.announcements.$get({ query: pageParam ? { cursor: pageParam } : {} })),
  initialPageParam: "",
  getNextPageParam: (last) => last.nextCursor ?? undefined,
  staleTime: 15_000,
  retry: false,
});

/** How many people "Everyone" reaches right now. */
export const announcementAudienceQuery = queryOptions({
  queryKey: ["admin", "announcements", "audience"],
  queryFn: async () => request<{ all: number }>(() => api.api.admin.announcements.audience.$get()),
  staleTime: 60_000,
  retry: false,
});

/** Retried by itself only with its Idempotency-Key (one per send): a retry after a landed send is answered with the first answer, never a second message to everyone. */
export const sendAnnouncement = (input: CreateAnnouncementInput) =>
  request<{ id: string; recipients: number }>(() => api.api.admin.announcements.$post({ json: input }), { write: true });
