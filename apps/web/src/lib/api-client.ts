import { createApiClient } from "@trace/api-client";

// Same origin: the `app` Worker forwards /api to the `api` Worker (ADR 0011),
// and Vite does the same in development. Cookies go with every call.
export const api = createApiClient(window.location.origin, { credentials: "include" });
