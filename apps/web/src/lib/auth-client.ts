import { CLIENT_HEADER, formatClient } from "@trace/shared/telemetry";
import { createAuthClient } from "better-auth/react";

// Better Auth client for the web app. Same origin as the API (the app Worker
// forwards /api, ADR 0011), so cookies just work and no baseURL is needed.
// Errors come back as { code, message, issues?, status } (ADR 0016).
export const authClient = createAuthClient({
  baseURL: typeof window === "undefined" ? undefined : window.location.origin,
  basePath: "/api/auth",
  fetchOptions: { headers: { [CLIENT_HEADER]: formatClient("web", __APP_RELEASE__) } },
});
