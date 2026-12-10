import { queryOptions } from "@tanstack/react-query";
import type { AdminPermission, AppConfig, AppControlKey } from "@trace/shared";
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

export const adminAuditQuery = (before?: number) =>
  queryOptions({
    queryKey: ["admin", "audit", before ?? "latest"],
    queryFn: async () =>
      request<{ entries: AuditEntry[]; nextBefore: number | null }>(() =>
        api.api.admin.audit.$get({ query: { limit: "50", ...(before ? { before: String(before) } : {}) } }),
      ),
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

export const adminUsersQuery = (q: string, before?: number) =>
  queryOptions({
    queryKey: ["admin", "users", q, before ?? "latest"],
    queryFn: async () =>
      request<{ users: AdminUser[]; nextBefore: number | null; total: number }>(() =>
        api.api.admin.users.$get({ query: { limit: "50", ...(q ? { q } : {}), ...(before ? { before: String(before) } : {}) } }),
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
