import type { SplitPercent } from "./money-plan-schemas";

export type { UpdateSettingsInput } from "./settings-schemas";

// Your preferences (issue #17): base currency, time zone, week start. Shared
// by the API and both apps so they agree on options and messages.

/** Currencies the app can count in (the old web app's list). */
export const CURRENCIES = ["INR", "USD", "EUR", "GBP", "JPY", "CAD", "AUD"] as const;
export type Currency = (typeof CURRENCIES)[number];
export const CURRENCY_NAMES: Record<Currency, string> = {
  INR: "Indian rupee",
  USD: "US dollar",
  EUR: "Euro",
  GBP: "British pound",
  JPY: "Japanese yen",
  CAD: "Canadian dollar",
  AUD: "Australian dollar",
};

/** Week start choices offered (0 Sunday … 6 Saturday). */
export const WEEK_STARTS = [
  { value: 1, label: "Monday" },
  { value: 0, label: "Sunday" },
  { value: 6, label: "Saturday" },
] as const;

export const DEFAULT_SETTINGS = { baseCurrency: "INR", timezone: "Asia/Kolkata", weekStartsOn: 1 } as const;

/** Whether a name is a real IANA time zone this runtime knows. */
export function isTimeZone(zone: string): boolean {
  try {
    new Intl.DateTimeFormat("en", { timeZone: zone });
    return true;
  } catch {
    return false;
  }
}


export type Settings = {
  baseCurrency: Currency;
  timezone: string;
  weekStartsOn: number;
  /** What you want to stay under per day and per week, in minor units; null when not set. */
  dailyLimit: number | null;
  weeklyLimit: number | null;
  /** Take-home pay a month in minor units (ADR 0036); null when not set (the plan uses the 3-month average). */
  monthlyIncome: number | null;
  /** The needs / wants / savings split; null when off. */
  split: SplitPercent | null;
  /** True once any money is in the app: the currency can't change after that. */
  currencyLocked: boolean;
  /** Unix ms of the last change. Send it back as `X-Base-Updated-At` when editing so a stale edit gets 409 `CONFLICT` (ADR 0032). */
  updatedAt: number;
};

/** Old names some browsers still report for a zone, and the name the picker uses (Calcutta is Kolkata). */
const ZONE_ALIASES: Record<string, string> = {
  "Asia/Calcutta": "Asia/Kolkata",
  "Asia/Katmandu": "Asia/Kathmandu",
  "Asia/Rangoon": "Asia/Yangon",
  "Asia/Saigon": "Asia/Ho_Chi_Minh",
  "Asia/Dacca": "Asia/Dhaka",
  "Atlantic/Faeroe": "Atlantic/Faroe",
  "Pacific/Truk": "Pacific/Chuuk",
};

/** The current name of a time zone, so a device that says "Asia/Calcutta" matches a saved "Asia/Kolkata". */
export function canonicalTimeZone(zone: string): string {
  return ZONE_ALIASES[zone] ?? zone;
}

/** "Asia/Kolkata" → "Kolkata (Asia)", for pickers. */
export function timeZoneLabel(zone: string): string {
  const parts = zone.split("/");
  const city = (parts.at(-1) ?? zone).replace(/_/g, " ");
  return parts.length > 1 ? `${city} (${parts[0]})` : city;
}

/**
 * The time zones this runtime knows, sorted by label, always including
 * `extra` (the saved one) and the default; some runtimes list old names
 * (Asia/Calcutta) or can't list at all.
 */
export function timeZones(extra: string[] = []): string[] {
  const intl = Intl as typeof Intl & { supportedValuesOf?: (key: string) => string[] };
  const listed = intl.supportedValuesOf?.("timeZone") ?? ["Asia/Dubai", "Asia/Singapore", "Europe/London", "America/New_York", "UTC"];
  const zones = new Set([...listed, DEFAULT_SETTINGS.timezone, ...extra]);
  return [...zones].sort((a, b) => timeZoneLabel(a).localeCompare(timeZoneLabel(b)));
}
