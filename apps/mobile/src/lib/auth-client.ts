import { expoClient } from "@better-auth/expo/client";
import { createAuthClient } from "better-auth/react";
import * as SecureStore from "expo-secure-store";
import { CLIENT_HEADER } from "@trace/shared/telemetry";
import { env } from "@/config/env";
import { CLIENT } from "@/lib/telemetry/reporter";

// Better Auth on the phone (ADR 0017). The Expo plugin keeps the session
// cookies in SecureStore (Android Keystore-backed) and sends them as a Cookie
// header to the `api` Worker; it reads them from Set-Cookie headers, never
// from response bodies (the API strips the token from JSON, ADR 0015).
export const authClient = createAuthClient({
  baseURL: env.apiUrl,
  basePath: "/api/auth",
  plugins: [expoClient({ scheme: "trace", storagePrefix: "trace", storage: SecureStore })],
  // Fail fast when the API can't be reached, so forms show "Can't reach Trace" instead of spinning.
  // The client header tells the API's logs which app and version called (ADR 0019).
  fetchOptions: { timeout: 10_000, headers: { [CLIENT_HEADER]: CLIENT } },
});
