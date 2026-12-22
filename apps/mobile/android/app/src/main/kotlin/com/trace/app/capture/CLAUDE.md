# Capture (Kotlin)
Purpose: native pipeline from SMS or notification to server ack: filter, encrypted outbox, upload. Runs without the Flutter UI.

## Files
- CaptureFilter.kt: privacy gate (OTP, sender, bank app, money) and `NotificationText`.
- DeviceMatcher.kt: cheap amount, last4, direction parse; used only to merge a held notification with its SMS.
- Outbox.kt: Room entity, DAO (`keptForReview`: acked, server `queued`, capture id, text kept), `OutboxStatus` (held, ready, acked, merged_into_sms, failed).
- OutboxRepository.kt: outbox state machine (5 min notification hold, merge, retention).
- Upload.kt: `CaptureParsing` (the full parser from `packages/sms-parser-kotlin`: money, skip or unknown), `UploadPayload` (builds the `captures/sync` body), `UrlConnectionHttp`, `UploadRunner` (batches of 50), `UploadWorker`, `UploadScheduler`, `CaptureEvents`, `CaptureGraph`.
- Reread.kt: `RereadRunner` (after an app update with a newer parser, sends a new parse for messages still waiting in Review), `RereadPolicy` (reads the `captures/reread` answer), `RereadState` (stored version, attempts, not-before; `CaptureSettings` on the phone).
- UploadPolicy.kt: pure decisions for the sync response: per-item results (created, queued, duplicate, rejected), 401, 403/408/429/5xx, other 4xx; backoff and Retry-After.
- Secure.kt: Keystore AES-GCM `TextCipher`, `ServerUrl` rules (https only, plus the emulator host in debug builds; `isValidSession`), `SecureCreds`, `CaptureSettings` (skip counters, `allowGenericSenders`, the re-read state).
- Receivers.kt: `SmsReceiver`, `BankNotificationListener`, `BootReceiver` (after a reboot or app update it also books the widget refresh and fills the widgets once, when a key is saved and a widget is placed).
- CaptureHostApiImpl.kt: Pigeon host API implementation, including `encryptCache`/`decryptCache` for the Home cache (separate Keystore key from the outbox) and the generic-sender switch.
- CaptureApi.g.kt: generated; never edit.

## Talks to
- Trace API: `POST /api/captures/sync` (`syncCapturesSchema`, max 50 items, ADR 0025). Headers: `Cookie: <session cookie>`, `expo-origin: trace://`, `x-trace-client: android/<version>`. Item `id` = outbox row UUID (retries carry the same id). The answer is `{ results: [{ id, outcome, reason, transactionId }] }`; errors are `{ code, message, issues? }`.
- Trace API: `POST /api/captures/reread` (same headers, max 50 items, unique capture ids). Body `{ items: [{ captureId, parserVersion, parse }] }`, `parse` built by `UploadPayload.parse` (the exact sync shape). Answer `{ results: [{ captureId, outcome: created|queued|skipped|duplicate, reason, transactionId }] }`. 429 uses the sync limit.
- Flutter: Pigeon `CaptureHostApi` and `CaptureEventsApi` (`pigeons/capture_api.dart`); Dart side is `lib/core/native/`.
- Android: WorkManager, Room, Keystore, EncryptedSharedPreferences, manifest components.

## Rules and gotchas
- A message the privacy filter drops is never written anywhere; skips are counted by reason, never stored as text.
- `rawText` is encrypted and wiped on ack or merge; failed rows wiped after 7 days; log rows pruned after 30 days. Exceptions (phone only, never uploaded, ADR 0027): a row the server queued for Review, or booked straight away (`created`, it waits in Review for a check), keeps its text until `forgetMessage` (30 days at most: `messageText` reads older as gone, `prune` deletes the row), and a row no parser format matched that the server queued (`unmatched`) keeps it in the unmatched log (90 days, 200 rows, `UNMATCHED_RETENTION_MS`, `UNMATCHED_MAX`). Room schema is version 2 (`MIGRATION_1_2` adds `unmatched`); change the entity only with a migration.
- Pigeon calls `messageText`, `forgetMessage`, `unmatchedMessages`, `clearUnmatchedMessages` read and wipe that kept text; their results go to Dart only and must never be logged.
- The stored credential is the Better Auth session cookie string (`better-auth.session_token=<token>.<sig>`, or the `__Secure-` variant), an opaque non-empty single line; the Pigeon parameter keeps its old name `apiKey`.
- The server gets parsed fields and a SHA-256 content hash, never the message text. One exception in shape, not in content: an item whose parse is `unknown` (the same test that flags the unmatched log) also carries `format`, a masked template (`MessageFormat.mask`, `MessageFormat.kt`, unit-tested in `MessageFormatTest`): bank-message words kept (same `VOCAB` list as the server's `capture-format.ts`, keep identical), every other word `{w}`, digit runs become `9`, amounts `{amt}`, OTP-like codes, emails, URLs and phone numbers `{x}`, whitespace collapsed, 400 characters at most; it can never hold a digit other than `9`. Absent for anything the parser read. Never logged; phone storage is unchanged (ADR 0027). The parse is the full `@trace/sms-parser` port (`packages/sms-parser-kotlin`, golden-tested against the TypeScript parser): parserId is the bank's, version 8 (UPI-Mandate and autopay set-up, modify and revoke notices are mandate notices), confidence 0.8 or more is auto-created by the server (rupees, account matched by digits), the rest waits in Review. Offers, reminders, failed attempts, mandate and fund notices are never sent: `UploadRunner` marks the row acked as `ignored` (reason kept, text wiped). Not yet run on a real phone (Android regex is ICU).
- 401 (session gone) stops uploads and sets reconnect-needed with rows kept; 403, 408, 429 (Retry-After, never shorter than backoff), 5xx and network errors retry with backoff; a 400 on a batch is resent one row at a time so only the bad row fails; other 4xx and `rejected` are permanent.
- Re-read after a parser update: `UploadWorker` runs `RereadRunner` after an upload run that ended `Done` (same WorkManager network constraint; `BootReceiver` kicks the worker on `MY_PACKAGE_REPLACED`). It runs only while `PARSER_VERSION` is above `CaptureSettings.rereadParserVersion` (missing = 0). It reads only `keptForReview` rows (never a row without a capture id, never one whose text is gone) and sends only those the current parser reads as money (an unknown or skip read cannot be better). created: `markReread` books it like a created upload (text kept for the Review check, no longer unmatched); queued: new reason, text kept, no longer unmatched; duplicate: marked like an upload duplicate (text wiped, no longer unmatched, `transactionId` kept); skipped or left out: untouched. A 400 or 422 on a batch is resent one item at a time; an item still refused alone is dropped from this run (row untouched, counts as done). The new version is stored only after every batch was answered; network errors, 403/408/429/5xx (Retry-After through `UploadPolicy`, persisted as `rereadNotBefore`), any other 4xx (a server without the endpoint answers 404) and a 2xx not our shape keep it and retry with backoff; 401 sets reconnect-needed like an upload. Nothing is logged.
- `setCredentials` also tells the widgets (`WidgetAccount.onCredentialsSet`: a different session wipes the widget numbers; the app writes them again); `clearCredentials` calls `WidgetAccount.onDisconnect`.
- `setCredentials` with a different server (scheme, host or port) clears the unsent queue ; `clearCredentials` clears everything.
- SMS sender default: only known bank or payment-app headers plus the user's allowlist. A generic `XX-NAME` header passes only with `allowGenericSenders` (off; headers are spoofable). Existing users may see fewer senders accepted.
- Release builds use R8 (`android/app/proguard-rules.pro`); keep rules for Room, WorkManager and security-crypto if classes disappear in release.
- Never log message text, sender or the session cookie. Receiver and listener ship disabled until the user turns capture on.
- Keep rules in `OutboxRepository` and `UploadPolicy` free of Android types so JVM tests cover them. See `docs/architecture.md`, `docs/security.md`.
- (Ticket 56, audit H3) `SecureCreds` also keeps Better Auth's `session_data` cookie (`setSessionData`, set from Dart through `OfflineChannel.kt`), cleared by `set` (a new token) and `clear`; `cookieHeader()` is the token plus it, and `authHeader()` hands that to Dart so the API's fast session check hits. `clearCredentials` also cancels the pending writes job and clears its list (`../pending/`).

## Tests
- `android/app/src/test/kotlin/com/trace/app/capture/`: `CaptureFilterTest`, `CaptureParsingTest`, `DeviceMatcherTest`, `OutboxMergeTest`, `UploadPolicyTest`, `RereadTest` (re-read after a parser update), `MiscTest`, `MessageKeepTest` (what text is kept, for how long, when it goes). `CaptureFilterTest` covers the sender rule. Run `(cd android && ./gradlew testDebugUnitTest)`.
- Device: `scripts/e2e_native.sh`, `integration_test/`. `docs/qa-matrix.md` rows 1 to 14, 19, 56, 57, 80, 81.
- (Audit H3) `SecureCreds.Creds.cookie` is the full `Cookie` header (token plus `session_data`); `Upload.kt` and `Reread.kt` send `creds.cookie`, not `apiKey`. The server's `duplicate` outcome (an SMS and a notification of the same payment) is an ack.

## Last changed
Re-read of kept Review messages after a parser update (`Reread.kt`, parser v7);
Ticket 56 (session cache cookie beside the token; sign-out clears the pending list);
PR #72 (stricter SMS senders, Home cache cipher, R8); PR #30 (wipe unsent captures on disconnect).
