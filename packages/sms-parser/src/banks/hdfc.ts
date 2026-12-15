// HDFC Bank. A card alert names the card by four plain digits and the shop after "At" ("Spent Rs.93.00 On HDFC Bank
// Card 5150 At ..PINE CORNER On 2026-10-03:..."); a NEFT credit carries the payer inside "NEFT Cr-<IFSC>-<NAME>-...";
// a NetBanking payment starts "Payment Successful!" and has no debit word. A credit card used on UPI (RuPay) starts
// "Txn Rs.40.00" with no debit word, and "At" holds the payee's UPI id with its start masked ("*9978@ybl", "*mart@icici")
// or "NA". The UPI id is the merchant when there is one (a person sees who was paid, and a category rule can learn
// it); "NA" names nobody, so there is no merchant.

import type { FoundAccount } from "../extract/account";
import type { FoundDirection } from "../extract/direction";
import { cleanParty, KnownBankParser, NAME, sharedParty } from "./known";

// "Txn Rs.40.00 On HDFC Bank Card 5150 At *9978@ybl by UPI 604455501122 On 10-12 ..." (lines joined)
const CARD_UPI = /^Txn\sRs\.?\s?[\d,.]{1,15}\sOn\sHDFC\sBank\sCard\s[x*]{0,4}\d{4}\sAt\s/i;
// The payee's UPI id right after "At", its start masked with a star: "*9978@ybl", "*mart@icici".
const CARD_UPI_ID = /^Txn\sRs\.?\s?[\d,.]{1,15}\sOn\sHDFC\sBank\sCard\s[x*]{0,4}\d{4}\sAt\s(\*?[\w.-]{1,60}@[A-Za-z][\w-]{0,30})(?![\w@])/i;

// "... from A/c ****5150 to <payee> via HDFC Bank NetBanking"
const NETBANKING_PAYEE = new RegExp(String.raw`\bA\/c\s[*xX]{0,8}\d{4}\sto\s${NAME}\svia\sHDFC Bank NetBanking\b`, "i");

export class HdfcParser extends KnownBankParser {
  readonly id = "hdfc";
  readonly bankName = "HDFC Bank";
  override readonly senderIds = ["HDFCBK"];
  override readonly packageNames = ["com.snapwork.hdfc"];

  protected readonly shapes = [
    /^Spent\sRs\.?\s?[\d,.]{1,15}\sOn\sHDFC\sBank\sCard\s[x*]{0,4}\d{4}\sAt\s/i,
    /^Sent\sRs\.?\s?[\d,.]{1,15}\sFrom\sHDFC\sBank\sA\/C\s[x*]{0,8}\d{4}\sTo\s/i,
    /\bdeposited\sin\sHDFC\sBank\sA\/c\s[x*]{1,8}\d{4}\b/i,
    /\bcredited\sto\sHDFC\sBank\sA\/c\s[x*]{1,8}\d{4}\b/i,
    /^Transaction\sReversed!\s?On\sHDFC\sBank\s/i,
    CARD_UPI,
    /^Payment\sSuccessful!\sRs\.?\s?[\d,.]{1,15}\sfrom\sA\/c\s[*xX]{0,8}\d{4}\sto\s/i,
  ];

  protected override direction(text: string): FoundDirection | null {
    const shared = super.direction(text);
    if (shared) return shared;
    if (CARD_UPI.test(text)) return { type: "expense", ambiguous: false };
    return /^Payment\sSuccessful!/i.test(text) && /\bfrom\sA\/c\b/i.test(text) ? { type: "expense", ambiguous: false } : null;
  }

  protected override account(text: string, type: "income" | "expense"): FoundAccount | null {
    const shared = super.account(text, type);
    if (shared) return shared;
    const card = text.match(/\bHDFC\sBank\s(?:credit\s|debit\s)?card\s[x*]{0,4}(\d{4})\b/i);
    return card ? { last4: card[1]!, instrument: "card" } : null;
  }

  protected override ref(text: string): string | undefined {
    if (CARD_UPI.test(text)) return text.match(/\bby\sUPI\s(\d{12})\b/i)?.[1] ?? super.ref(text);
    return super.ref(text);
  }

  protected override merchant(text: string, type: "income" | "expense"): string | undefined {
    // The UPI id as written, never "NA" (no payee) and never a name the message does not give.
    if (CARD_UPI.test(text)) return text.match(CARD_UPI_ID)?.[1];
    const patterns = [
      new RegExp(String.raw`^Spent\b(?:[^.]|\.(?=\d)){0,80}?\bAt\s\.{0,4}${NAME}\sOn\s\d`, "i"), // card spend
      new RegExp(String.raw`\bReversed!(?:[^.]|\.(?=\d)){0,80}?\bBy\s${NAME}\sOn\s\d`, "i"), // card reversal
      /\bNEFT\s?Cr-[A-Z0-9]{1,20}-([^-.]{2,60})/i, // NEFT credit
      NETBANKING_PAYEE,
    ];
    for (const re of patterns) {
      const party = cleanParty(text.match(re)?.[1]);
      if (party) return party;
    }
    return sharedParty(super.merchant(text, type));
  }
}
