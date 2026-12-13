import { z } from "zod";
import { AMOUNT_MAX } from "./accounts";
import { NOTE_MAX, PAGE_SIZE, PAYEE_MAX, TRANSACTION_TYPES, shapeIssues } from "./transactions";

// The transaction request shapes (zod). The pure rules live in transactions.ts, which the web app imports
// eagerly; keep zod out of that file so it stays out of the entry chunk.

const localDate = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, "Pick a date.");

const fields = {
  type: z.enum(TRANSACTION_TYPES),
  amount: z.number({ message: "Enter an amount like 250 or 250.50." }).int().positive("Enter an amount like 250 or 250.50.").max(AMOUNT_MAX, "That is more than can be saved in one amount."),
  accountId: z.uuid("Pick an account."),
  toAccountId: z.uuid("Pick the account the money goes to.").nullable(),
  categoryId: z.uuid("Pick a category.").nullable(),
  occurredAt: z.number().int().positive(),
  localDate,
  payee: z.string().trim().max(PAYEE_MAX, `Keep it under ${PAYEE_MAX} characters.`).nullable(),
  note: z.string().trim().max(NOTE_MAX, `Keep it under ${NOTE_MAX} characters.`).nullable(),
};

/** POST /api/transactions. The app makes the id, so a retry can't add it twice. */
export const createTransactionSchema = z
  .object({
    id: z.uuid(),
    ...fields,
    toAccountId: fields.toAccountId.default(null),
    categoryId: fields.categoryId.default(null),
    payee: fields.payee.default(null),
    note: fields.note.default(null),
  })
  .superRefine((t, ctx) => {
    for (const issue of shapeIssues(t)) ctx.addIssue({ code: "custom", path: [issue.path], message: issue.message });
  })
  .transform((t) => (t.type === "transfer" ? { ...t, categoryId: null } : { ...t, toAccountId: null }));
export type CreateTransactionInput = z.input<typeof createTransactionSchema>;

/** PATCH /api/transactions/:id: any field; the server checks the merged result's shape. */
export const updateTransactionSchema = z
  .object(fields)
  .partial()
  .refine((v) => Object.keys(v).length > 0, "Send at least one change.");
export type UpdateTransactionInput = z.infer<typeof updateTransactionSchema>;

export const listTransactionsSchema = z.object({
  from: localDate.optional(),
  to: localDate.optional(),
  accountId: z.uuid().optional(),
  categoryId: z.uuid().optional(),
  type: z.enum(TRANSACTION_TYPES).optional(),
  q: z.string().trim().max(100).optional(),
  cursor: z.string().max(200).optional(),
  limit: z.coerce.number().int().min(1).max(100).default(PAGE_SIZE),
});
export type ListTransactionsQuery = z.input<typeof listTransactionsSchema>;
