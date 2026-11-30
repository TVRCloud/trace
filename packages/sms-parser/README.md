# @trace/sms-parser

Reads Indian bank and payment-app SMS and notifications into structured data. It runs on the phone: the capture
module hands it the text, it returns parsed fields, and only those fields sync ([ADR 0012](../../docs/adr/0012-batched-capture-sync.md)).
Ported from the old app's production parser (`PARSER_VERSION = 6`) with all its fixtures.

Pure TypeScript with no dependencies and nothing Node-only, so it runs in Hermes (React Native) and Cloudflare Workers.

## API

```ts
import { parseCapture, CONFIDENCE_AUTO_CREATE, PARSER_VERSION } from "@trace/sms-parser";

const result = parseCapture(text, receivedAt, { sender: "VM-HDFCBK-S" }); // or { packageName: "com.snapwork.hdfc" }
if (result.kind === "money" && result.confidence >= CONFIDENCE_AUTO_CREATE) {
  // book it; below 0.8 it goes to the Review inbox
}
```

- `parseCapture(text, receivedAt?, source?)` returns a `CaptureParse`, one of:
  - `MoneyParse`: `type` (income/expense), `amountMinor` (paise), `currency`, `last4`, `instrument` (card/account),
    `merchant`, `ref`, `bankName`, `date`, `hasTime`, and when printed `balanceMinor` / `availableLimitMinor`.
    `atm` marks a cash withdrawal; `cardPayment` a credit card bill payment (always below the auto-create line).
  - `LoanEmiParse`, `MandateParse` (AutoPay / e-mandate set up or changed: no money moved),
    `InvestmentParse` (fund house note: the bank sends its own debit), `IgnoredParse`, `UnknownParse`.
- `confidence` is 0 to 1. `CONFIDENCE_AUTO_CREATE` (0.8) is the line for booking without review. Foreign currency is
  capped at 0.6, card bill payments and "declined" wording at 0.5, reversals at 0.75.
- `PARSER_VERSION`: store it with each parse, so captures can be re-read when the parser improves.
- `createCaptureParser(parsers)` builds a parser over your own list of bank parsers (tests); `BANK_PARSERS`,
  `findBankParser`, `normaliseSender` expose the registry. Accounts are matched by `last4` (ICICI, Canara, Jana and
  HSBC mask to three digits).
- `@trace/sms-parser/parse-report`: counts how saved captures parse per sender (counts and sender ids only), to see
  which banks need a parser.

## Pipeline

In order: Unicode NFKC (styled letters read as plain text), OTP, mandate and fund-house notices, ignore rules, exact
formats (Navi EMI, IDFC card spend), the bank's own parser picked by SMS header or app package, the generic parser,
then `unknown`. A bank parser earns its confidence bonus only from its own message shapes, never from the sender.

## What is ignored

OTPs and verification codes, promotions and offers, due and bill reminders, pre-debit and "will be debited" notices,
failed or declined payments, and collect requests. Mandate and fund-house notices are returned as their own kinds,
never as money.

## Privacy

No network, no storage, no logging: the parser is a pure function of the text and `receivedAt`. Folio numbers keep
only their last four digits. Never log or send the input text (docs/guidelines/coding.md).

## Layout

`src/parse.ts` (pipeline), `ignore.ts`, `notices.ts`, `formats.ts`, `generic.ts`, `base.ts` (shared steps every bank
parser runs), `registry.ts` and `sender.ts`, `extract/` (amount, account, balance, direction, merchant), `banks/` (one
file per bank, grouped in `banks/groups/`). Fixtures sit next to each bank (`banks/<bank>.test.ts`) and use
`testing/read-all.ts`. Ticket numbers in comments refer to the old app's tracker.

## Kotlin port and the golden file

The Android app runs `packages/sms-parser-kotlin`, a Kotlin port of this parser. To keep them the same, every message the tests here parse is exported with the answer to `golden/parse-golden.json` (`pnpm --filter @trace/sms-parser golden`; `src/golden.test.ts` fails when the file is stale). The Kotlin test (`cd packages/sms-parser-kotlin && ./gradlew test`) must match every entry. Change the parser here, regenerate the golden file, then port the change.
