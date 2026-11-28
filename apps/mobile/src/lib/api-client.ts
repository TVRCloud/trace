import { createApiClient } from "@trace/api-client";
import { CLIENT_HEADER } from "@trace/shared/telemetry";
import { authClient } from "@/lib/auth-client";
import { CLIENT } from "@/lib/telemetry/reporter";
import { env } from "@/config/env";

// The phone calls the `api` Worker directly (ADR 0011). The session lives in
// SecureStore (Better Auth's Expo plugin); each request sends it as a Cookie
// header, read fresh so a sign-in or refresh is picked up at once. Until
// Phase 2 sync (ADR 0012), screens read the API directly (ADR 0024).
export const api = createApiClient(env.apiUrl, { credentials: "omit" }, async () => {
  const headers: Record<string, string> = { [CLIENT_HEADER]: CLIENT };
  const cookie = await authClient.getCookie();
  if (cookie) headers.cookie = cookie;
  return headers;
});
