import { z } from "zod";
import { type SplitPercent, monthlyIncomeSchema, splitSchema } from "./money-plan-schemas";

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

/** A spend limit in minor units; null clears it. */
const limitSchema = z.number().int("Enter a whole amount.").min(1, "Enter an amount above zero.").max(100_000_000_00, "That is more than the app can count.").nullable();

export const updateSettingsSchema = z
  .object({
    baseCurrency: z.enum(CURRENCIES, { message: "Pick one of the listed currencies." }),
    timezone: z.string().max(64).refine(isTimeZone, "Pick a time zone from the list."),
    weekStartsOn: z.number().int().min(0, "Pick a day of the week.").max(6, "Pick a day of the week."),
    dailyLimit: limitSchema,
    weeklyLimit: limitSchema,
    /** Take-home pay a month (ADR 0036); null uses the 3-month average. */
    monthlyIncome: monthlyIncomeSchema,
    /** Needs / wants / savings in whole percents adding up to 100; null turns the split off. */
    split: splitSchema.nullable(),
  })
  .partial()
  .refine((v) => Object.keys(v).length > 0, "Send at least one change.");
export type UpdateSettingsInput = z.infer<typeof updateSettingsSchema>;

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
