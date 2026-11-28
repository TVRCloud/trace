import { queryOptions } from "@tanstack/react-query";
import { type AdminPermission, type AppConfig, type AppControlKey, isApiErrorBody } from "@trace/shared";
import { api } from "@/lib/api-client";

// The admin area's API calls (ADR 0021). The server checks everything; the
// client only uses the answers to decide what to show.

/** A non-2xx answer, with the status and code so the UI can react (403 forbidden, 428 confirm password, 409 conflict). */
export class AdminApiError extends Error {
  constructor(
    readonly status: number,
    readonly code: string,
    message: string,
  ) {
    super(message);
  }
}

async function ok<T>(res: Response): Promise<T> {
  if (res.ok) return (await res.json()) as T;
  const body: unknown = await res.json().catch(() => null);
  if (isApiErrorBody(body)) throw new AdminApiError(res.status, body.code, body.message);
  throw new AdminApiError(res.status, "INTERNAL_ERROR", "Something went wrong. Try again.");
}

export type AdminMe = { userId: string; role: string; permissions: AdminPermission[]; stepUpUntil: number | null };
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
  queryFn: async () => ok<AdminConfig>(await api.api.admin.config.$get()),
  staleTime: 15_000,
  retry: false,
});

export const adminAuditQuery = (before?: number) =>
  queryOptions({
    queryKey: ["admin", "audit", before ?? "latest"],
    queryFn: async () =>
      ok<{ entries: AuditEntry[]; nextBefore: number | null }>(
        await api.api.admin.audit.$get({ query: { limit: "50", ...(before ? { before: String(before) } : {}) } }),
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
      ok<{ users: AdminUser[]; nextBefore: number | null; total: number }>(
        await api.api.admin.users.$get({ query: { limit: "50", ...(q ? { q } : {}), ...(before ? { before: String(before) } : {}) } }),
      ),
    staleTime: 30_000,
    retry: false,
  });

export async function saveAppControl(key: AppControlKey, value: unknown, expectedUpdatedAt: number | null) {
  return ok<{ key: string; value: unknown; updatedAt: number }>(
    await api.api.admin.config[":key"].$put({ param: { key }, json: { value, expectedUpdatedAt } }),
  );
}

/** Confirms the admin's password for STEP_UP_MINUTES (a Better Auth route, rate limited). */
export async function confirmPassword(password: string): Promise<{ until: number }> {
  return ok(
    await fetch("/api/auth/admin/step-up", {
      method: "POST",
      credentials: "same-origin",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ password }),
    }),
  );
}
