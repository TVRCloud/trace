// @trace/sms-parser: reads Indian bank and payment-app SMS and notifications into structured data, on the device.
// The package entry; everything a caller needs is exported here.

export { createCaptureParser, parseCapture, SHARED_PARSER_IDS } from "./parse";
export { CONFIDENCE_AUTO_CREATE, PARSER_VERSION } from "./types";
export type {
  CaptureParse,
  IgnoredParse,
  InvestmentParse,
  LoanEmiParse,
  MandateParse,
  MessageSource,
  MoneyParse,
  UnknownParse,
} from "./types";
export { toMinorUnits } from "./extract/amount";
export { isAtmWithdrawal, isCardPayment } from "./extract/direction";
export { BankParser, type NormalisedSource } from "./base";
export { BANK_PARSERS, findBankParser } from "./registry";
export { normaliseSender, normaliseSource } from "./sender";
