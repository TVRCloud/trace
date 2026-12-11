import { z } from "zod";
import type { Paise } from "./money";
import type { Transaction } from "./transactions";

// Captured bank messages (ADR 0025). The phone parses each message with
// @trace/sms-parser and sends only parsed fields and a content hash; the raw
// text never leaves the phone.

export const CAPTURE_CHANNELS = ["sms", "notification"] as const;
export type CaptureChannel = (typeof CAPTURE_CHANNELS)[number];
export const CAPTURE_REASONS = ["low_confidence", "no_matching_account", "card_payment", "foreign_currency", "not_money"] as const;
export type CaptureReason = (typeof CAPTURE_REASONS)[number];
export const SYNC_BATCH_MAX = 50;

export const REASON_TEXT: Record<CaptureReason, string> = {
  low_confidence: "Not sure this was read right",
  no_matching_account: "No account matches these digits",
  card_payment: "A card bill payment: check which card",
  foreign_currency: "Paid in another currency",
  not_money: "Couldn't find an amount",
};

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
  localDate: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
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

/** rejected: the id belongs to another account (never reused); the phone drops the item. */
export type CaptureOutcome = "created" | "queued" | "duplicate" | "rejected";
export type SyncResult = { id: string; outcome: CaptureOutcome; reason: CaptureReason | null; transactionId: string | null };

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

/** created: now a transaction; queued: still in Review with the new read; skipped: nothing changed. */
export type RereadOutcome = "created" | "queued" | "skipped";
export type RereadResult = { captureId: string; outcome: RereadOutcome; reason: CaptureReason | null; transactionId: string | null };

/** A capture as Review shows it. */
export type Capture = {
  id: string;
  channel: CaptureChannel;
  sender: string | null;
  packageName: string | null;
  receivedAt: number;
  localDate: string;
  type: "expense" | "income" | null;
  amount: Paise | null;
  currency: string | null;
  last4: string | null;
  merchant: string | null;
  bankName: string | null;
  reason: CaptureReason | null;
  /** The account the digits point at, when there is exactly one. */
  accountId: string | null;
  transactionId: string | null;
};

export type ReviewItem = Transaction & { capture: Capture | null };
export type ReviewInbox = { needsReview: ReviewItem[]; couldntMatch: Capture[] };

/** Resolve a waiting capture by creating its transaction. */
export const resolveCaptureSchema = z.object({
  transactionId: z.uuid(),
  accountId: z.uuid("Pick an account."),
  categoryId: z.uuid("Pick a category."),
  type: z.enum(["expense", "income"]),
  amount: z.number().int().positive("Enter an amount like 250 or 250.50."),
  payee: z.string().trim().max(100).nullable(),
  /** Save these digits on the account so its next messages match (old rememberDigits). */
  rememberDigits: z.boolean().default(true),
});
export type ResolveCaptureInput = z.input<typeof resolveCaptureSchema>;

export const confirmSchema = z.object({
  /** Also file every later payment to this merchant under the chosen category. */
  remember: z.boolean().default(false),
});

/** The decision the server makes for one parsed message (old decideMoney), before duplicates and account matching. */
export function captureDecision(p: CaptureParsed, autoCreateAt = 0.8): { create: boolean; reason: CaptureReason | null } {
  if (p.kind !== "money" || !p.amount || !p.type) return { create: false, reason: "not_money" };
  if (p.cardPayment) return { create: false, reason: "card_payment" };
  if (p.currency && p.currency !== "INR") return { create: false, reason: "foreign_currency" };
  if (p.confidence < autoCreateAt) return { create: false, reason: "low_confidence" };
  return { create: true, reason: null };
}

/** Lower-cased, single-spaced merchant text: the key a category rule matches on. */
export function merchantKey(merchant: string): string {
  return merchant.trim().toLowerCase().replace(/\s+/g, " ").slice(0, 100);
}
