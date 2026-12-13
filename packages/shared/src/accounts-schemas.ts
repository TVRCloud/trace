import { z } from "zod";
import { ACCOUNTS_MAX, ACCOUNT_COLORS, ACCOUNT_NAME_MAX, ACCOUNT_TYPES, AMOUNT_MAX, CARD_NAME_MAX, CARD_NETWORKS, MATCH_DIGITS_MAX } from "./accounts";
import { INSTITUTION_IDS } from "./institutions";

// The account request shapes (zod). The pure rules and labels live in accounts.ts, which the web app imports
// eagerly; keep zod out of that file so it stays out of the entry chunk.

const lastFour = z.string().regex(/^\d{4}$/, "Use exactly 4 digits for the last digits, like 1234.");
const day = (what: string) =>
  z.number().int().min(1, `The ${what} day is a day of the month, 1 to 31.`).max(31, `The ${what} day is a day of the month, 1 to 31.`);

/**
 * A card as sent to the API (ADR 0028). The limit belongs to the card's credit line:
 * `shareLimitWith` (another of the person's credit cards) puts this card on that
 * card's line and the limit sent here is ignored; null gives the card a line of
 * its own with `creditLimit`. `billTogether` makes the card use its line's bill and
 * due day (one statement for every card on the line that says so); otherwise the
 * card keeps its own.
 */
export const cardDetailsSchema = z.object({
  network: z.enum(CARD_NETWORKS).nullable(),
  nameOnCard: z.string().trim().max(CARD_NAME_MAX, `Keep it under ${CARD_NAME_MAX} characters.`).nullable(),
  lastFour: lastFour.nullable(),
  creditLimit: z.number().int().positive("Enter the credit limit as an amount, like 150000.").max(AMOUNT_MAX).nullable(),
  billDay: day("billing").nullable(),
  dueDay: day("due").nullable(),
  shareLimitWith: z.uuid("Pick one of your credit cards.").nullable().default(null),
  billTogether: z.boolean().default(false),
});
export type CardDetails = z.infer<typeof cardDetailsSchema>;

const name = z.string().trim().min(1, "Give the account a name.").max(ACCOUNT_NAME_MAX, `Keep it under ${ACCOUNT_NAME_MAX} characters.`);
const openingBalance = z.number().int().min(-AMOUNT_MAX).max(AMOUNT_MAX);
const matchDigits = z.array(lastFour).max(MATCH_DIGITS_MAX, `Add at most ${MATCH_DIGITS_MAX}.`);
/** The bank or provider behind the account (an INSTITUTION_IDS id), null when not known. */
const institution = z.enum(INSTITUTION_IDS, "Pick a bank from the list.").nullable();

/** POST /api/accounts. The app makes the id (UUIDv7), so a retried create can't duplicate. */
export const createAccountSchema = z.object({
  id: z.uuid(),
  name,
  type: z.enum(ACCOUNT_TYPES),
  openingBalance: openingBalance.default(0),
  color: z.enum(ACCOUNT_COLORS).nullable().default(null),
  institution: institution.default(null),
  card: cardDetailsSchema.nullable().default(null),
  matchDigits: matchDigits.default([]),
  /** Whether money moved in counts as saved in the plan (ADR 0036). Left out: on for investment accounts only. */
  countsAsSavings: z.boolean().optional(),
});
export type CreateAccountInput = z.input<typeof createAccountSchema>;

/** PATCH /api/accounts/:id. Only the fields sent change; the type is fixed once created. */
export const updateAccountSchema = z
  .object({
    name,
    openingBalance,
    color: z.enum(ACCOUNT_COLORS).nullable(),
    institution,
    card: cardDetailsSchema.nullable(),
    matchDigits,
    archived: z.boolean(),
    countsAsSavings: z.boolean(),
  })
  .partial()
  .refine((v) => Object.keys(v).length > 0, "Send at least one change.");
export type UpdateAccountInput = z.infer<typeof updateAccountSchema>;

export const reorderAccountsSchema = z.object({
  ids: z.array(z.uuid()).min(1).max(ACCOUNTS_MAX),
});
