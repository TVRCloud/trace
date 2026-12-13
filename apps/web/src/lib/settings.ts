import { type QueryClient, queryOptions } from "@tanstack/react-query";
import { setDefaultCurrency } from "@trace/shared/money";
import { DEFAULT_SETTINGS, type Settings, type UpdateSettingsInput } from "@trace/shared/settings";
import { conflictCurrent } from "@/lib/api-error";
import { api } from "@/lib/api-client";
import { baseOptions, request } from "@/lib/request";

// Your settings (issue #17), shared by every feature: the base currency for
// money, and the time zone and week start for "this week" and "today".

export const settingsQuery = queryOptions({
  queryKey: ["settings"],
  queryFn: async (): Promise<Settings> => {
    const settings = await request<Settings>(() => api.api.settings.$get());
    setDefaultCurrency(settings.baseCurrency);
    return settings;
  },
  staleTime: 5 * 60_000,
});

/** Settings to use before the real ones arrive. */
export const FALLBACK_SETTINGS: Settings = { ...DEFAULT_SETTINGS, dailyLimit: null, weeklyLimit: null, monthlyIncome: null, split: null, currencyLocked: true, updatedAt: 0 };

/** `base` is the settings' updatedAt the edit started from, sent as X-Base-Updated-At: the API answers 409 CONFLICT with `current` when they changed on another device (ADR 0032). */
export async function saveSettings(input: UpdateSettingsInput, base?: number): Promise<Settings> {
  const settings = await request<Settings>(() => api.api.settings.$patch({ json: input }, baseOptions(base)), { write: true });
  setDefaultCurrency(settings.baseCurrency);
  return settings;
}

/** The updatedAt the loaded settings carry: what an edit is made from. Undefined before they load (last write wins). */
export function settingsBase(queryClient: QueryClient): number | undefined {
  const updatedAt = queryClient.getQueryData<Settings>(settingsQuery.queryKey)?.updatedAt;
  // A row from before the API sent updatedAt is not a base.
  return updatedAt ? updatedAt : undefined;
}

/**
 * Saves from the loaded settings' updatedAt. On a "changed on another device"
 * answer the newest settings replace the cached ones, so showing the latest
 * and trying again both start from them.
 */
export async function saveSettingsFrom(queryClient: QueryClient, input: UpdateSettingsInput): Promise<Settings> {
  try {
    return await saveSettings(input, settingsBase(queryClient));
  } catch (error) {
    const latest = conflictCurrent<Settings>(error);
    if (latest) {
      queryClient.setQueryData(settingsQuery.queryKey, latest);
      setDefaultCurrency(latest.baseCurrency);
    }
    throw error;
  }
}
