# 0025. SMS and notification capture, and the Review inbox

- Status: Accepted (the capture code now lives in the Flutter app's Kotlin, [ADR 0026](0026-flutter-android-app.md); the Expo module and JavaScript parse described here were removed. The server contract is unchanged; amended by [0030](0030-capture-formats.md): a masked message format is logged for messages that go to Review)
- Date: 2026-11-29

## Context

Issues #23 and #25. The old app caught bank SMS and bank-app notifications with native Kotlin (receiver, notification listener, privacy filter, encrypted outbox, WorkManager upload) and sent the raw text to the server, which parsed it and kept it encrypted. Trace ships as a sideloaded APK from GitHub releases (ADR 0022). Google Play restricts SMS permissions to a short list of exceptions, and we could not confirm from Google's pages that money-management apps qualify. Android 13 and later also block SMS and notification access for sideloaded apps until the person turns on "Allow restricted settings" for the app.

## Decision

- **Distribution (#23):** the sideloaded APK keeps SMS and notification capture. The capture setup screen walks people through "Allow restricted settings" once. A future Play Store build will ship notification capture only.
- **Native catch, JavaScript parse:** a local Expo module (`apps/mobile/modules/trace-capture`, Kotlin) ports the old receivers, the privacy filter (OTP drop, bank sender or chosen bank app, a money word) and an encrypted outbox (Android Keystore AES-GCM). The receivers start a Headless JS task (`TraceCaptureSync`, registered in `apps/mobile/index.ts`) that reads the outbox, parses with `@trace/sms-parser` (the same TypeScript the tests cover), and sends one batch; the app also syncs whenever it opens, which covers any background start Android refuses. No WorkManager. One parser, no Kotlin copy.
- **Raw text stays on the phone:** the outbox keeps it encrypted for 30 days so Review can show it; the server gets parsed fields and a SHA-256 content hash for duplicate detection (ADR 0012), never the text.
- **Server rules (from the old ingest):**
  - duplicates are dropped by `(user_id, content_hash)`;
  - the account is matched by last 4 digits (bank-message digits and card digits); one match only;
  - a money message with confidence at least 0.8 and a matched account becomes a transaction (`source` sms or notification, `review_status` unreviewed, category from a rule or Other), except card bill payments and foreign currency, which wait in Review;
  - everything else waits in Review with a reason: low confidence, no matching account, card payment, foreign currency;
  - OTP, promotions, reminders, mandates and investment notices are dropped on the phone and never sent.
- **Review:** "Needs review" (unreviewed captured transactions: confirm, correct, "Not mine", "Mark duplicate") and "Couldn't match" (waiting captures: create with an account, or discard). "Always do this for {merchant}" saves a category rule.

## Consequences

- No raw message text on the server: less to protect, but the server can't re-parse old messages when the parser improves; the phone can, while it still holds the text.
- A parser fix ships with an app update (the in-app updater, ADR 0023).
- Kotlin can only be checked on a device or the CI-built APK; Expo Go can't load it.

## Amendment (2026-12-11): card bill payments and an atomic resolve

- **A card bill payment is resolved as a transfer.** A `card_payment` message waits in Review because a bill payment is money moved from a bank to a card, not spending. `POST /api/review/captures/{id}/resolve` takes `type: "transfer"` with `accountId` (the bank it was paid from) and `toAccountId` (the credit card), and no category. The card must be the caller's, live, not archived, a credit card and not the same account, and the paid-from account must not be a credit card ("Pick the account the bill was paid from."); anything else is 400 `VALIDATION_ERROR` with an issue on `accountId`, `toAccountId` or `categoryId`. Expense and income are unchanged. `rememberDigits` saves the message's digits on the card. The inbox gives each waiting message `suggestedToAccountId`: for a card payment the one live, unarchived credit card whose card last 4 or saved digits match the message (`matchAccount` rules), else null.
- **Resolve is one write batch.** The capture's UPDATE matches only while it is still pending, then `GUARD_MISSED` (ADR 0032), then the transaction INSERT and the digits. A double tap, another device, or a resolve racing a discard can never make two transactions or a resolved capture without one; an insert that fails (the transaction id is taken: 409 `CONFLICT`) rolls the capture back to waiting. The same `transactionId` sent again after it landed answers that transaction (200, ADR 0032); a message already resolved with another transaction, discarded, or someone else's stays 404 `NOT_FOUND`, as clients already handle. Tested on a real local D1 (`review-resolve.d1.test.ts`).
