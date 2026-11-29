import { localDate } from "@trace/shared/accounts";
import type { CaptureItem, CaptureParsed } from "@trace/shared/captures";
import { type CaptureParse, PARSER_VERSION, parseCapture } from "@trace/sms-parser";

// Turning a caught message into what the server takes (ADR 0025): parsed
// fields only. Pure, so it is tested without a phone.

/** A message as the capture module's outbox hands it over. */
export type CaughtMessage = { id: string; channel: "sms" | "notification"; sender: string | null; packageName: string | null; text: string; hash: string; receivedAt: number };

/** Parsed fields the server takes, or null for messages that aren't payments (OTP, promo, mandate, fund notices). */
export function toParsed(p: CaptureParse): CaptureParsed | null {
  const base = { parserVersion: PARSER_VERSION, atm: false, cardPayment: false, balance: null, occurredAt: null, ref: null, bankName: null };
  if (p.kind === "money") {
    return {
      ...base,
      kind: "money",
      parserId: p.parserId.slice(0, 40),
      confidence: p.confidence,
      type: p.type,
      amount: p.amountMinor,
      currency: p.currency,
      last4: p.last4 ?? null,
      instrument: p.instrument ?? null,
      merchant: p.merchant?.slice(0, 100) ?? null,
      ref: p.ref?.slice(0, 60) ?? null,
      bankName: p.bankName?.slice(0, 60) ?? null,
      occurredAt: p.date && p.hasTime ? p.date.getTime() : null,
      atm: !!p.atm,
      cardPayment: !!p.cardPayment,
      balance: p.balanceMinor ?? null,
    };
  }
  if (p.kind === "loan_emi_payment") {
    return { ...base, kind: "money", parserId: p.parserId.slice(0, 40), confidence: p.confidence, type: "expense", amount: p.amountMinor, currency: "INR", last4: null, instrument: null, merchant: p.lenderName.slice(0, 100) };
  }
  if (p.kind === "unknown") {
    return { ...base, kind: "unknown", parserId: "unknown", confidence: 0, type: null, amount: null, currency: null, last4: null, instrument: null, merchant: null };
  }
  return null;
}

export function toCaptureItem(o: CaughtMessage): CaptureItem | null {
  const parse = toParsed(parseCapture(o.text, new Date(o.receivedAt), { sender: o.sender, packageName: o.packageName }));
  if (!parse) return null;
  const day = parse.occurredAt ?? o.receivedAt;
  return {
    id: o.id,
    channel: o.channel,
    sender: o.sender?.slice(0, 40) ?? null,
    packageName: o.packageName?.slice(0, 120) ?? null,
    contentHash: o.hash,
    receivedAt: o.receivedAt,
    localDate: localDate(new Date(day)),
    parse,
  };
}

