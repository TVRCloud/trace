import type { CaptureParsed } from "./captures-schemas";
import type { Paise } from "./money";
import type { Transaction } from "./transactions";

export type { CaptureItem, CaptureParsed, RereadItem, ResolveCaptureInput } from "./captures-schemas";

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

/** rejected: the id belongs to another account (never reused); the phone drops the item. */
export type CaptureOutcome = "created" | "queued" | "duplicate" | "rejected";
export type SyncResult = { id: string; outcome: CaptureOutcome; reason: CaptureReason | null; transactionId: string | null };

/** created: now a transaction; queued: still in Review with the new read; duplicate: the same payment as another capture, discarded (transactionId when that one is booked); skipped: nothing changed. */
export type RereadOutcome = "created" | "queued" | "duplicate" | "skipped";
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
  /**
   * For a card bill payment (reason `card_payment`) waiting in Review: the live, unarchived credit card whose card
   * last 4 or bank-message digits equal the message's digits, to preselect as the transfer's "to" account. Null when
   * none or more than one card matches, and for every other capture. Only `GET /api/review` fills it.
   */
  suggestedToAccountId: string | null;
};

export type ReviewItem = Transaction & { capture: Capture | null };
export type ReviewInbox = { needsReview: ReviewItem[]; couldntMatch: Capture[] };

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
