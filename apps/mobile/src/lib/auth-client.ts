import { expoClient } from "@better-auth/expo/client";
import { createAuthClient } from "better-auth/react";
import * as SecureStore from "expo-secure-store";

// Better Auth on the phone (ADR 0017). The Expo plugin keeps the session
// cookies in SecureStore (Android Keystore-backed) and sends them as a Cookie
// header to the `api` Worker; it reads them from Set-Cookie headers, never
// from response bodies (the API strips the token from JSON, ADR 0015).
const baseURL = process.env.EXPO_PUBLIC_API_URL;
if (!baseURL) throw new Error("EXPO_PUBLIC_API_URL is not set (apps/mobile/.env)");

export const authClient = createAuthClient({
  baseURL,
  basePath: "/api/auth",
  plugins: [expoClient({ scheme: "trace", storagePrefix: "trace", storage: SecureStore })],
});
