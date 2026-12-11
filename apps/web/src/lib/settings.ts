import { queryOptions } from "@tanstack/react-query";
import { setDefaultCurrency } from "@trace/shared/money";
import { DEFAULT_SETTINGS, type Settings, type UpdateSettingsInput } from "@trace/shared/settings";
import { api } from "@/lib/api-client";
import { request } from "@/lib/request";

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
export const FALLBACK_SETTINGS: Settings = { ...DEFAULT_SETTINGS, dailyLimit: null, weeklyLimit: null, monthlyIncome: null, split: null, currencyLocked: true };

export async function saveSettings(input: UpdateSettingsInput): Promise<Settings> {
  const settings = await request<Settings>(() => api.api.settings.$patch({ json: input }), { write: true });
  setDefaultCurrency(settings.baseCurrency);
  return settings;
}
