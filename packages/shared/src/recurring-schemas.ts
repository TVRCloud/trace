import { z } from "zod";
import { AMOUNT_MAX } from "./accounts";
import { RECURRING_UNITS, isCalendarDate } from "./recurring";
import { NOTE_MAX, PAYEE_MAX, TRANSACTION_TYPES, shapeIssues } from "./transactions";

// The recurring request shapes (zod). The schedule maths lives in recurring.ts, which the web app imports
// eagerly; keep zod out of that file so it stays out of the entry chunk.

const localDate = z.string().refine(isCalendarDate, "Pick a real date (from the year 1900).");
const fields = {
  type: z.enum(TRANSACTION_TYPES),
  amount: z.number({ message: "Enter an amount like 250 or 250.50." }).int().positive("Enter an amount like 250 or 250.50.").max(AMOUNT_MAX, "That is more than can be saved in one amount."),
  accountId: z.uuid("Pick an account."),
  toAccountId: z.uuid("Pick the account the money goes to.").nullable(),
  categoryId: z.uuid("Pick a category.").nullable(),
  payee: z.string().trim().max(PAYEE_MAX, `Keep it under ${PAYEE_MAX} characters.`).nullable(),
  note: z.string().trim().max(NOTE_MAX, `Keep it under ${NOTE_MAX} characters.`).nullable(),
  every: z.number().int("Enter a whole number.").min(1, "Repeat at least every 1.").max(365, "Repeat at most every 365."),
  unit: z.enum(RECURRING_UNITS),
  startDate: localDate,
  endDate: localDate.nullable(),
  autoPost: z.boolean(),
};

/** POST /api/recurring. The app makes the id, so a retry can't add it twice. */
export const createRecurringSchema = z
  .object({
    id: z.uuid(),
    ...fields,
    toAccountId: fields.toAccountId.default(null),
    categoryId: fields.categoryId.default(null),
    payee: fields.payee.default(null),
    note: fields.note.default(null),
    every: fields.every.default(1),
    endDate: fields.endDate.default(null),
    autoPost: fields.autoPost.default(false),
  })
  .superRefine((s, ctx) => {
    for (const issue of shapeIssues(s)) ctx.addIssue({ code: "custom", path: [issue.path], message: issue.message });
    if (s.endDate !== null && s.endDate < s.startDate) ctx.addIssue({ code: "custom", path: ["endDate"], message: "The end date is before the start date." });
  })
  .transform((s) => (s.type === "transfer" ? { ...s, categoryId: null } : { ...s, toAccountId: null }));
export type CreateRecurringInput = z.input<typeof createRecurringSchema>;

/** PATCH /api/recurring/:id: any field, and `paused`. Changing the schedule restarts it from the next date on or after today. */
export const updateRecurringSchema = z
  .object({ ...fields, paused: z.boolean() })
  .partial()
  .refine((v) => Object.keys(v).length > 0, "Send at least one change.");
export type UpdateRecurringInput = z.infer<typeof updateRecurringSchema>;
