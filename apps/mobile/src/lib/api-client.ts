import { createApiClient } from "@trace/api-client";
import { env } from "@/config/env";

// The phone calls the `api` Worker directly (ADR 0011). Screens read local
// SQLite first and use this only for batched sync (ADR 0012).
export const api = createApiClient(env.apiUrl);
