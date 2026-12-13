import { z } from "zod";
import { monthlyIncomeSchema, splitSchema } from "./money-plan-schemas";
import { CURRENCIES, isTimeZone } from "./settings";

// The settings request shape (zod). The options and time zone helpers live in settings.ts, which the web app
// imports eagerly; keep zod out of that file so it stays out of the entry chunk.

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
