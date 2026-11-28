import { createApiClient } from "@trace/api-client";
import { CLIENT_HEADER } from "@trace/shared/telemetry";
import { CLIENT } from "@/lib/telemetry/reporter";
import { env } from "@/config/env";

// The phone calls the `api` Worker directly (ADR 0011). Screens read local
// SQLite first and use this only for batched sync (ADR 0012).
export const api = createApiClient(env.apiUrl, { headers: { [CLIENT_HEADER]: CLIENT } });
