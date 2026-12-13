import { z } from "zod";
import { AMOUNT_MAX } from "./accounts";
import { CAPTURE_CHANNELS, SYNC_BATCH_MAX } from "./captures";
import { isCalendarDate } from "./recurring";

// The captured-message request shapes (zod). The reasons, texts and decision rule live in captures.ts, which the
// web app imports eagerly; keep zod out of that file so it stays out of the entry chunk.

const parsed = z.object({
  kind: z.enum(["money", "unknown"]),
  parserId: z.string().max(40),
  parserVersion: z.number().int().min(1).max(1000),
  confidence: z.number().min(0).max(1),
  type: z.enum(["expense", "income"]).nullable(),
  /** Minor units of `currency`. */
  amount: z.number().int().min(0).max(1_000_000_000_000).nullable(),
  currency: z.string().length(3).nullable(),
  last4: z.string().regex(/^\d{3,4}$/).nullable(),
  instrument: z.enum(["card", "account"]).nullable(),
  merchant: z.string().max(100).nullable(),
  ref: z.string().max(60).nullable(),
  bankName: z.string().max(60).nullable(),
  /** When the message says it happened (ms), else null: the receive time is used. */
  occurredAt: z.number().int().positive().nullable(),
  atm: z.boolean(),
  cardPayment: z.boolean(),
  balance: z.number().int().nullable(),
});
export type CaptureParsed = z.infer<typeof parsed>;

export const captureItemSchema = z.object({
  /** The phone's outbox row id: retries carry the same id. */
  id: z.uuid(),
  channel: z.enum(CAPTURE_CHANNELS),
  sender: z.string().max(40).nullable(),
  packageName: z.string().max(120).nullable(),
  /** SHA-256 hex of the normalised text, for duplicates; the text itself stays on the phone. */
  contentHash: z.string().regex(/^[0-9a-f]{64}$/),
  receivedAt: z.number().int().positive(),
  /** The person's day when it was received (or happened). */
  localDate: z.string().refine(isCalendarDate, "Send a real calendar day (YYYY-MM-DD)."),
  parse: parsed,
  /**
   * The phone's masked template of a message it could not use (ADR 0030), sent
   * for the Review queue only: letters and words kept, every digit run replaced
   * by `9`, an amount like `Rs 1,234.50` replaced by `{amt}`, nothing else of
   * the message. Never the raw text. The server masks it again and stores it
   * with no link to the person; it is read to improve the parsers.
   */
  format: z.string().max(400).nullable().optional(),
});
export type CaptureItem = z.infer<typeof captureItemSchema>;

export const syncCapturesSchema = z.object({ items: z.array(captureItemSchema).min(1).max(SYNC_BATCH_MAX) });

/**
 * A newer parser's read of a message still waiting in Review (ADR 0027 amendment). The phone keeps the
 * encrypted text of pending items, re-parses it after an app update and sends only the new parse; the
 * text still never leaves the phone.
 */
export const rereadItemSchema = z.object({
  /** The capture's id (the phone's outbox row id). */
  captureId: z.uuid(),
  /** The parser version that made this read; only a newer version than the stored one is considered. */
  parserVersion: z.number().int().min(1).max(1000),
  parse: parsed,
});
export type RereadItem = z.infer<typeof rereadItemSchema>;

export const rereadCapturesSchema = z.object({
  items: z
    .array(rereadItemSchema)
    .min(1)
    .max(SYNC_BATCH_MAX)
    .superRefine((items, ctx) => {
      const seen = new Set<string>();
      items.forEach((item, i) => {
        if (seen.has(item.captureId)) ctx.addIssue({ code: "custom", path: [i, "captureId"], message: "Each capture can be sent once." });
        seen.add(item.captureId);
      });
    }),
});

/**
 * Resolve a waiting capture by creating its transaction. An expense or income takes a category; a transfer (a card
 * bill paid from a bank account, reason `card_payment`) takes `accountId` (from, the bank) and `toAccountId` (to, the
 * credit card) and no category.
 */
export const resolveCaptureSchema = z
  .object({
    transactionId: z.uuid(),
    accountId: z.uuid("Pick an account."),
    /** Required for expense and income; absent or null for a transfer. */
    categoryId: z.uuid("Pick a category.").nullable().optional(),
    /** Transfer only: the credit card the bill payment went to. Absent or null otherwise. */
    toAccountId: z.uuid("Pick the card this paid.").nullable().optional(),
    type: z.enum(["expense", "income", "transfer"]),
    amount: z.number().int().positive("Enter an amount like 250 or 250.50.").max(AMOUNT_MAX, "That is more than can be saved in one amount."),
    payee: z.string().trim().max(100).nullable(),
    /** Save these digits on the account so its next messages match (old rememberDigits). On a transfer: on the card. */
    rememberDigits: z.boolean().default(true),
  })
  .superRefine((v, ctx) => {
    if (v.type === "transfer") {
      if (v.categoryId) ctx.addIssue({ code: "custom", path: ["categoryId"], message: "A card bill payment has no category." });
      if (!v.toAccountId) ctx.addIssue({ code: "custom", path: ["toAccountId"], message: "Pick the card this paid." });
      else if (v.toAccountId === v.accountId) ctx.addIssue({ code: "custom", path: ["toAccountId"], message: "Pick a card other than the account it was paid from." });
      return;
    }
    if (!v.categoryId) ctx.addIssue({ code: "custom", path: ["categoryId"], message: "Pick a category." });
    if (v.toAccountId) ctx.addIssue({ code: "custom", path: ["toAccountId"], message: "Only a transfer goes to a second account." });
  });
export type ResolveCaptureInput = z.input<typeof resolveCaptureSchema>;

export const confirmSchema = z.object({
  /** Also file every later payment to this merchant under the chosen category. */
  remember: z.boolean().default(false),
});
