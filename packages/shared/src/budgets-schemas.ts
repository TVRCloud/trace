import { z } from "zod";
import { AMOUNT_MAX } from "./accounts";
import { ALERT_MAX, ALERT_MIN } from "./budgets";

// The budget request shapes (zod). The level and totals rules live in budgets.ts, which the web app imports
// eagerly; keep zod out of that file so it stays out of the entry chunk.

const month = z.string().regex(/^\d{4}-\d{2}$/, "Pick a month.");
const amount = z.number({ message: "Enter an amount greater than 0, like 5000." }).int().positive("Enter an amount greater than 0, like 5000.").max(AMOUNT_MAX);
const alertPercent = z.number().int().min(ALERT_MIN).max(ALERT_MAX);

export const createBudgetSchema = z.object({
  id: z.uuid(),
  categoryId: z.uuid("Pick or type a category."),
  month,
  amount,
  alertPercent: alertPercent.default(80),
  rollover: z.boolean().default(false),
  active: z.boolean().default(true),
});
export type CreateBudgetInput = z.input<typeof createBudgetSchema>;

export const updateBudgetSchema = z
  .object({ amount, alertPercent, rollover: z.boolean(), active: z.boolean() })
  .partial()
  .refine((v) => Object.keys(v).length > 0, "Send at least one change.");
export type UpdateBudgetInput = z.infer<typeof updateBudgetSchema>;
