import type { AppConfig } from "@trace/shared";
import { useContext, useEffect, useRef, useState } from "react";
import { AppState } from "react-native";
import { AppConfigContext, fetchAppConfig, loadCachedAppConfig } from "@/lib/app-config";

/** The current app controls (ADR 0020). */
export function useAppConfig(): AppConfig {
  return useContext(AppConfigContext);
}

const REFRESH_MS = 60_000;

/**
 * Root-only: holds the app controls, starting from the cache, refreshed at
 * launch and when the app returns to the foreground (at most once a minute).
 */
export function useAppConfigSource(): AppConfig {
  const [config, setConfig] = useState(loadCachedAppConfig);
  const last = useRef(0);
  useEffect(() => {
    const refresh = () => {
      if (Date.now() - last.current < REFRESH_MS) return;
      last.current = Date.now();
      void fetchAppConfig().then((next) => next && setConfig(next));
    };
    refresh();
    const sub = AppState.addEventListener("change", (state) => state === "active" && refresh());
    return () => sub.remove();
  }, []);
  return config;
}
