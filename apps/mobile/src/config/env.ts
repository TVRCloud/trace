import Constants from "expo-constants";
import { z } from "zod";
import { resolveApiUrl } from "@/utils/api-url";

// Public settings, checked once at startup so a missing value fails loudly
// instead of as a confusing network error. In development the API address is
// found automatically (utils/api-url.ts): `pnpm dev:all`, scan, done.

const apiUrl = resolveApiUrl({
  explicit: process.env.EXPO_PUBLIC_API_URL,
  hostUri: Constants.expoConfig?.hostUri,
  dev: __DEV__,
});

const parsed = z
  .object({ apiUrl: z.url("No API URL: set EXPO_PUBLIC_API_URL (apps/mobile/.env.production) for builds") })
  .parse({ apiUrl });

export const env = { apiUrl: parsed.apiUrl };
