import { hc } from "hono/client";
import type { AppType } from "@trace/api";

export function createApiClient(baseUrl: string, init?: RequestInit) {
  return hc<AppType>(baseUrl, { init });
}

export type ApiClient = ReturnType<typeof createApiClient>;
