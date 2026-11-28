import { queryOptions } from "@tanstack/react-query";
import { isApiErrorBody } from "@trace/shared";
import { setDefaultCurrency } from "@trace/shared/money";
import { DEFAULT_SETTINGS, type Settings, type UpdateSettingsInput } from "@trace/shared/settings";
import { api } from "@/lib/api-client";

// Your settings (issue #17), shared by every feature: the base currency for
// money, and the time zone and week start for "this week" and "today".

export const settingsQuery = queryOptions({
  queryKey: ["settings"],
  queryFn: async (): Promise<Settings> => {
    const res = await api.api.settings.$get();
    if (!res.ok) throw Object.assign(new Error("Your settings didn't load."), { status: res.status });
    const settings = (await res.json()) as Settings;
    setDefaultCurrency(settings.baseCurrency);
    return settings;
  },
  staleTime: 5 * 60_000,
});

/** Settings to use before the real ones arrive. */
export const FALLBACK_SETTINGS: Settings = { ...DEFAULT_SETTINGS, currencyLocked: true };

export async function saveSettings(input: UpdateSettingsInput): Promise<Settings> {
  const res = await api.api.settings.$patch({ json: input });
  const body: unknown = await res.json().catch(() => null);
  if (!res.ok) throw new Error(isApiErrorBody(body) ? body.message : "Couldn't save. Try again.");
  const settings = body as Settings;
  setDefaultCurrency(settings.baseCurrency);
  return settings;
}
