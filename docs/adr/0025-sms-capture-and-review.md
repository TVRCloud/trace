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
- **Review:** "Needs review" (unreviewed captured transactions: confirm, correct, "Not mine", "Mark duplicate") and "Needs an account" (waiting captures: create with an account, or discard). "Always do this for {merchant}" saves a category rule.

## Consequences

- No raw message text on the server: less to protect, but the server can't re-parse old messages when the parser improves; the phone can, while it still holds the text.
- A parser fix ships with an app update (the in-app updater, ADR 0023).
- Kotlin can only be checked on a device or the CI-built APK; Expo Go can't load it.

## Amendment (2026-12-11): card bill payments and an atomic resolve

- **A card bill payment is resolved as a transfer.** A `card_payment` message waits in Review because a bill payment is money moved from a bank to a card, not spending. `POST /api/review/captures/{id}/resolve` takes `type: "transfer"` with `accountId` (the bank it was paid from) and `toAccountId` (the credit card), and no category. The card must be the caller's, live, not archived, a credit card and not the same account, and the paid-from account must not be a credit card ("Pick the account the bill was paid from."); anything else is 400 `VALIDATION_ERROR` with an issue on `accountId`, `toAccountId` or `categoryId`. Expense and income are unchanged. `rememberDigits` saves the message's digits on the card. The inbox gives each waiting message `suggestedToAccountId`: for a card payment the one live, unarchived credit card whose card last 4 or saved digits match the message (`matchAccount` rules), else null.
- **Resolve is one write batch.** The capture's UPDATE matches only while it is still pending, then `GUARD_MISSED` (ADR 0032), then the transaction INSERT and the digits. A double tap, another device, or a resolve racing a discard can never make two transactions or a resolved capture without one; an insert that fails (the transaction id is taken: 409 `CONFLICT`) rolls the capture back to waiting. The same `transactionId` sent again after it landed answers that transaction (200, ADR 0032); a message already resolved with another transaction, discarded, or someone else's stays 404 `NOT_FOUND`, as clients already handle. Tested on a real local D1 (`review-resolve.d1.test.ts`).

## Amendment (2026-12-13): one payment by SMS and by notification, and a bill already logged by hand

- **Same payment, two channels:** `POST /api/captures/sync` keeps one. An incoming message is a duplicate of an earlier capture of yours (waiting or resolved) when it came through the other channel, has the same type and amount, arrives within 10 minutes, has the same card or account digits (with no digits on a side, only an equal reference joins them), and a compatible reference (two different references are two payments) and merchant (when both have one, one contains the other). The answer is `duplicate` with the first one's `transactionId` (null while it waits in Review). The copy is stored as a discarded capture with no reason, so a retry answers `duplicate` again and its hash is known; it never becomes a transaction or a Review item. Messages in one sync are checked against each other too. `POST /api/captures/reread` applies the same rule to a better re-read (another channel, same type, amount and digits, within 10 minutes of the stored capture's time): a twin already booked makes the capture `duplicate` (discarded, no transaction, `transactionId` of the booked one); a twin still in Review loses to a re-read that is booked, otherwise the re-read is the `duplicate`. The nearby captures come in the same first read batch.
- **A card bill already logged by hand:** resolving a waiting message as "Paid my card bill" first looks for a live transfer between the same two accounts, same amount, dated within 3 days of the message and linked to no message. If there is one, the message is linked to it (the transfer gets the capture id and is confirmed), nothing new is made, the balances do not move and the answer is that transfer, so its `id` can differ from the `transactionId` sent. The same resolve again (even with a new `transactionId`) answers the same transfer. The link and the capture update are one guarded batch; if the transfer is deleted or linked elsewhere meanwhile the batch stops and the resolve runs again as a plain create.
