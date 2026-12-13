import { z } from "zod";
import { bucketSchema } from "./money-plan-schemas";
import { TRENDS_TOP_PAYEES } from "./trends";

// Trends' contract (ADR 0036 v2): GET /api/insights/trends. One response, worked out by trends.ts from the monthly
// rollup (category_month_totals, transfer_month_totals). Shared by the API, web and Android. All amounts are paise.

/** One period (a calendar month until the month start day lands, wave 3b). */
export const trendsPeriodSchema = z.object({
  key: z.string().describe("YYYY-MM, the period's label"),
  start: z.string().describe("First day, YYYY-MM-DD"),
  end: z.string().describe("Last day, YYYY-MM-DD"),
  current: z.boolean(),
  daysLeft: z.number().int().optional().describe("Days left in the period; only on the current one"),
  income: z.number().int(),
  refunds: z.number().int().describe("Always 0 until refunds land (wave 3c)"),
  spent: z
    .object({ needs: z.number().int(), wants: z.number().int(), unsorted: z.number().int() })
    .describe("With the split off (basis plain) everything is in unsorted"),
  saved: z.number().int().describe("Transfers into savings minus out, plus savings-bucket spending; can be negative"),
  savingsRate: z.number().int().nullable().describe("Whole percent of income; null when income is 0 or the period is still running"),
});

export const trendsCategorySchema = z.object({
  categoryId: z.string().describe("A top-level category (subcategories are rolled into it)"),
  bucket: bucketSchema.nullable(),
  spent: z.number().int().describe("In the selected period"),
  average: z.number().int().nullable().describe("Mean of the full periods before the selected one; null when there is none"),
  change: z.number().int().nullable().describe("spent minus average; null with no average"),
  history: z.array(z.number().int()).describe("Spent per period, oldest first, same length as periods"),
});

export const trendsPayeeSchema = z.object({ name: z.string(), count: z.number().int(), amount: z.number().int() });

export const trendsSchema = z.object({
  monthStartsOn: z.number().int().describe("1 until the month start day lands (wave 3b)"),
  basis: z.enum(["split", "plain"]).describe("split: needs and wants are shown apart; plain: the split is off"),
  periods: z.array(trendsPeriodSchema).describe("Oldest first; the current one is last"),
  selected: z.string().describe("The period key the table and payees are for"),
  categories: z.array(trendsCategorySchema).describe("Most spent in the selected period first"),
  payees: z.array(trendsPayeeSchema).max(TRENDS_TOP_PAYEES),
  firstDate: z.string().nullable().describe("The date of the first transaction"),
  calendarNote: z.string().nullable().describe("Reserved for the month start day (3b); null for now"),
});

export type TrendsPeriod = z.infer<typeof trendsPeriodSchema>;
export type TrendsCategory = z.infer<typeof trendsCategorySchema>;
export type TrendsPayee = z.infer<typeof trendsPayeeSchema>;
export type Trends = z.infer<typeof trendsSchema>;
