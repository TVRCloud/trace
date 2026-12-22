import { useSyncExternalStore } from "react";
import { getTheme, resolveTheme, setTheme, subscribeTheme } from "@/lib/theme-store";

/** The current theme choice, what's showing (light or dark), and a setter. */
export function useTheme() {
  const choice = useSyncExternalStore(subscribeTheme, getTheme, () => "system" as const);
  return { choice, resolved: resolveTheme(choice), setTheme };
}
