import { hc } from "hono/client";
import type { AppType } from "@trace/api";

/**
 * The typed API client. `headers` runs before every request, for values that
 * change or must be added to every call (the client name and version).
 *
 * Never put headers in `init`: Hono's client applies `init` last, so
 * `init.headers` replaces the headers it builds, including
 * `Content-Type: application/json` for `json` bodies, and every write is
 * refused by the API's JSON-only guard. Use the `headers` argument.
 */
export function createApiClient(
  baseUrl: string,
  init?: RequestInit,
  headers?: () => Record<string, string> | Promise<Record<string, string>>,
) {
  return hc<AppType>(baseUrl, { init, headers });
}

export type ApiClient = ReturnType<typeof createApiClient>;
