import { hc } from "hono/client";
import type { AppType } from "@trace/api";

/**
 * The typed API client. `headers` runs before every request, for values that
 * change (the mobile app's session cookie, read from SecureStore).
 */
export function createApiClient(
  baseUrl: string,
  init?: RequestInit,
  headers?: () => Record<string, string> | Promise<Record<string, string>>,
) {
  return hc<AppType>(baseUrl, { init, headers });
}

export type ApiClient = ReturnType<typeof createApiClient>;
