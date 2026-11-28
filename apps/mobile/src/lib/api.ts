import { createApiClient } from "@trace/api-client";

// The phone calls the `api` Worker directly (ADR 0011). Screens read local
// SQLite first and use this only for batched sync (ADR 0012).
const baseUrl = process.env.EXPO_PUBLIC_API_URL;
if (!baseUrl) throw new Error("EXPO_PUBLIC_API_URL is not set (apps/mobile/.env)");

export const api = createApiClient(baseUrl);
