import type { Settings, UpdateSettingsInput } from "@trace/shared/settings";

export const CURRENCY_FIXED_TEXT = "Your currency is fixed once you have money in the app.";
export const CHANGED_ELSEWHERE_TEXT = "Changed on another device. Showing the latest.";

/**
 * What a refused settings save says (the same rule as Android). The currency
 * clashes with the rule that it is fixed once money is in the app (another one
 * is held now); anything else clashes with a change made on another device.
 * `sent` is what this browser sent, `current` the settings as the server has them.
 */
export function settingsConflictText(sent: UpdateSettingsInput, current: Settings | null): string {
  if (sent.baseCurrency !== undefined && current?.baseCurrency !== sent.baseCurrency) return CURRENCY_FIXED_TEXT;
  return CHANGED_ELSEWHERE_TEXT;
}
