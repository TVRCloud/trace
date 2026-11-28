/** Port of the local API Worker (`pnpm dev:api`). */
export const DEV_API_PORT = 8787;

/**
 * The API's base URL.
 * - An explicit EXPO_PUBLIC_API_URL always wins (production builds set it in .env.production).
 * - In development without one, use the computer Metro is served from (Expo's hostUri,
 *   e.g. "192.168.0.172:8081"), so a phone on the same Wi-Fi reaches the local API with
 *   no setup. The Android emulator reaches the same address.
 */
export function resolveApiUrl({ explicit, hostUri, dev }: { explicit?: string; hostUri?: string | null; dev: boolean }): string | undefined {
  if (explicit) return explicit;
  if (!dev || !hostUri) return undefined;
  const host = hostUri.split(":")[0];
  return host ? `http://${host}:${DEV_API_PORT}` : undefined;
}
