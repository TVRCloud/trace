import { createApiClient } from "@trace/api-client";
import { CLIENT_HEADER, formatClient } from "@trace/shared/telemetry";

// Same origin: the `app` Worker forwards /api to the `api` Worker (ADR 0011),
// and Vite does the same in development. Cookies go with every call.
// Every call says which app and build made it, for the API's logs (ADR 0019).
export const api = createApiClient(window.location.origin, {
  credentials: "include",
  headers: { [CLIENT_HEADER]: formatClient("web", __APP_RELEASE__) },
});
