// Turns bank / UPI message text (SMS or app notification) into structured data. Runs on the phone (Hermes, ADR 0012):
// the raw text never leaves it, only the parsed fields sync. Pure: no network, no storage, no clock other than the
// receivedAt it is given.
//
// Order matters: an OTP is dropped first, then a mandate notice or a fund house's note (notices.ts: no money moved
// here, never booked), then the other messages that must never become transactions (offers, due reminders, failures;
// ignore.ts), then the exact known formats whatever the sender (formats.ts), then the parser of the bank that sent it,
// picked by sender or app package (registry.ts), then the generic parser for the common Indian bank phrasing
// (generic.ts). Every result carries a confidence from 0 to 1; the app only auto-creates a transaction at
// CONFIDENCE_AUTO_CREATE or above and sends the rest to the Review inbox.

import type { BankParser } from "./base";
import { parseIdfcCardSpend, parseLoanEmi } from "./formats";
import { genericParser } from "./generic";
import { ignoreReason } from "./ignore";
import { parseInvestment, parseMandateNotice } from "./notices";
import { BANK_PARSERS, findBankParser } from "./registry";
import type { CaptureParse, MessageSource } from "./types";

/** Parser ids that are not a bank parser: the ignore checks, the exact formats, the generic parser and "none". */
export const SHARED_PARSER_IDS: ReadonlySet<string> = new Set([
  "ignore",
  "mandate",
  "investment",
  "navi_emi",
  "idfc_card_spend",
  "generic",
  "none",
]);

/**
 * Called after every parse; null in production. The golden export (testing/golden-setup.ts) sets it while the tests
 * run, to record each message with the parser's answer. The Kotlin port in apps/mobile must give the same answers.
 */
export const parseObserver: {
  current:
    | ((call: { text: string; receivedAt: Date; source: MessageSource | undefined; parsers: readonly BankParser[]; result: CaptureParse }) => void)
    | null;
} = { current: null };

/** A parse function over a given set of bank parsers. `parseCapture` is this over BANK_PARSERS; tests pass their own. */
export function createCaptureParser(parsers: readonly BankParser[]) {
  return function parse(raw: string, receivedAt: Date = new Date(), source?: MessageSource): CaptureParse {
    // Styled Unicode letters (mathematical bold, full width) read as plain text, so an OTP written in them is still
    // ignored and a bank alert in them is still read.
    const observed = (result: CaptureParse): CaptureParse => {
      parseObserver.current?.({ text: raw, receivedAt, source, parsers, result });
      return result;
    };
    const text = raw.normalize("NFKC");
    const reason = ignoreReason(text);
    if (reason === "otp") return observed({ kind: "ignored", parserId: "ignore", confidence: 1, reason });
    // A fund house's note never comes from a bank: a bank's message about a SIP or a redemption is the money itself.
    const bank = findBankParser(source, parsers);
    const notice = parseMandateNotice(text) ?? (bank ? null : parseInvestment(text, receivedAt));
    if (notice) return observed(notice);
    if (reason) return observed({ kind: "ignored", parserId: "ignore", confidence: 1, reason });

    return observed(
      parseLoanEmi(text) ??
        parseIdfcCardSpend(text, receivedAt) ??
        bank?.parse(text, receivedAt) ??
        genericParser.parse(text, receivedAt) ?? { kind: "unknown", parserId: "none", confidence: 0 },
    );
  };
}

export const parseCapture = createCaptureParser(BANK_PARSERS);
