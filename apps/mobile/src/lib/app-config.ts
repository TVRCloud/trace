import { type AppConfig, DEFAULT_APP_CONFIG, parseAppConfig } from "@trace/shared";
import Storage from "expo-sqlite/kv-store";
import { createContext } from "react";
import { env } from "@/config/env";
import { CLIENT } from "@/lib/telemetry/reporter";

// App controls (ADR 0020), the Firebase Remote Config way: start with the
// values cached last time (defaults on first run) so nothing flickers, fetch
// fresh values in the background, and save them for the next time a screen
// that uses them opens. Offline keeps the last known values.

const KEY = "app-config";
const TIMEOUT_MS = 3000;

export function loadCachedAppConfig(): AppConfig {
  try {
    const raw = Storage.getItemSync(KEY);
    return raw ? parseAppConfig(JSON.parse(raw)) : DEFAULT_APP_CONFIG;
  } catch {
    return DEFAULT_APP_CONFIG;
  }
}

/** Fresh values from GET /api/config, saved for next launch; undefined when the API can't be reached. */
export async function fetchAppConfig(): Promise<AppConfig | undefined> {
  try {
    const res = await fetch(`${env.apiUrl}/api/config`, {
      headers: { "x-trace-client": CLIENT },
      signal: AbortSignal.timeout(TIMEOUT_MS),
    });
    if (!res.ok) return undefined;
    const config = parseAppConfig(((await res.json()) as { config?: unknown }).config);
    try {
      Storage.setItemSync(KEY, JSON.stringify(config));
    } catch {
      // Not cached: next launch fetches again.
    }
    return config;
  } catch {
    return undefined;
  }
}

export const AppConfigContext = createContext<AppConfig>(DEFAULT_APP_CONFIG);
