import { useQuery } from "@tanstack/react-query";
import { FALLBACK_SETTINGS, settingsQuery } from "@/lib/settings";

/** Your settings, or the defaults until they load (never blocks a screen). */
export function useSettings() {
  const query = useQuery(settingsQuery);
  return query.data ?? FALLBACK_SETTINGS;
}
