import { queryOptions } from "@tanstack/react-query";
import { type AppConfig, type AppControlKey, isApiErrorBody } from "@trace/shared";
import { api } from "@/lib/api-client";

export type AdminConfig = {
  config: AppConfig;
  meta: Partial<Record<AppControlKey, { updatedAt: number; updatedBy: string | null }>>;
};

/** Thrown for non-2xx answers, carrying the status so callers can tell "not an admin" (403) from a failure. */
export class AdminConfigError extends Error {
  constructor(
    readonly status: number,
    message: string,
  ) {
    super(message);
  }
}

async function failure(res: Response): Promise<never> {
  const body: unknown = await res.json().catch(() => null);
  throw new AdminConfigError(res.status, isApiErrorBody(body) ? body.message : "Something went wrong. Try again.");
}

/**
 * App controls with their change history (ADR 0020). Answers null for a
 * non-admin (403), so the Settings page simply doesn't show the section.
 */
export const adminConfigQuery = queryOptions({
  queryKey: ["admin-config"],
  queryFn: async (): Promise<AdminConfig | null> => {
    const res = await api.api.admin.config.$get();
    if (res.status === 403 || res.status === 401) return null;
    if (!res.ok) return failure(res);
    return (await res.json()) as AdminConfig;
  },
  staleTime: 30_000,
  retry: false,
});

/** Saves one control; resolves with when it was saved. */
export async function saveAppControl(key: AppControlKey, value: unknown): Promise<{ updatedAt: number }> {
  const res = await api.api.admin.config[":key"].$put({ param: { key }, json: { value } });
  if (!res.ok) return failure(res);
  return (await res.json()) as { updatedAt: number };
}
