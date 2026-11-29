# Capture (Kotlin)
Purpose: native pipeline from SMS or notification to server ack: filter, encrypted outbox, upload. Runs without the Flutter UI.

## Files
- CaptureFilter.kt: privacy gate (OTP, sender, bank app, money) and `NotificationText`.
- DeviceMatcher.kt: cheap amount, last4, direction parse; SMS vs held notification match.
- Outbox.kt: Room entity, DAO, `OutboxStatus` (held, ready, acked, merged_into_sms, failed).
- OutboxRepository.kt: outbox state machine (5 min notification hold, merge, retention).
- Upload.kt: `UploadPayload`, `UploadRunner`, `UploadWorker`, `UploadScheduler`, `CaptureEvents`, `CaptureGraph`.
- UploadPolicy.kt: pure decisions for 2xx, 401, 408/429/5xx, other 4xx; backoff and Retry-After.
- Secure.kt: Keystore AES-GCM `TextCipher`, `ServerUrl` rules, `SecureCreds`, `CaptureSettings` (skip counters, `allowGenericSenders`).
- Receivers.kt: `SmsReceiver`, `BankNotificationListener`, `BootReceiver` (after a reboot or app update it also books the widget refresh and fills the widgets once, when a key is saved and a widget is placed).
- CaptureHostApiImpl.kt: Pigeon host API implementation, including `encryptCache`/`decryptCache` for the Home cache (separate Keystore key from the outbox) and the generic-sender switch.
- CaptureApi.g.kt: generated; never edit.

## Talks to
- Web API: `POST /api/integrations/captures` with `Idempotency-Key` = row UUID.
- Flutter: Pigeon `CaptureHostApi` and `CaptureEventsApi` (`pigeons/capture_api.dart`); Dart side is `lib/core/native/`.
- Android: WorkManager, Room, Keystore, EncryptedSharedPreferences, manifest components.

## Rules and gotchas
- A dropped message is never written anywhere; skips are counted by reason, never stored as text.
- `rawText` is encrypted and wiped on ack or merge; failed rows wiped after 7 days; log rows pruned after 30 days.
- 401 stops uploads and sets reconnect-needed with rows kept; 429 waits for the longer of backoff and Retry-After; other 4xx is permanent.
- `setCredentials` also tells the widget refresh (`WidgetRefreshScheduler.onCredentialsSet`: a different key wipes the widget numbers, then it fills them); `clearCredentials` cancels it.
- `setCredentials` with a different server (scheme, host or port) clears the unsent queue and and any changed key or URL restarts the alert check from now (`AlertsScheduler.resetForNewCredentials`); `clearCredentials` clears everything and cancels the alert check (`AlertsScheduler.disable`).
- SMS sender default: only known bank or payment-app headers plus the user's allowlist. A generic `XX-NAME` header passes only with `allowGenericSenders` (off; headers are spoofable). Existing users may see fewer senders accepted.
- Release builds use R8 (`android/app/proguard-rules.pro`); keep rules for Room, WorkManager and security-crypto if classes disappear in release.
- Never log message text, sender or key. Receiver and listener ship disabled until the user turns capture on.
- Keep rules in `OutboxRepository` and `UploadPolicy` free of Android types so JVM tests cover them. See `docs/architecture.md`, `docs/security.md`.

## Tests
- `android/app/src/test/kotlin/app/trace/money/capture/`: `CaptureFilterTest`, `DeviceMatcherTest`, `OutboxMergeTest`, `UploadPolicyTest`, `MiscTest`. `CaptureFilterTest` covers the sender rule. Run `(cd android && ./gradlew testDebugUnitTest)`.
- Device: `scripts/e2e_native.sh`, `integration_test/`. `docs/qa-matrix.md` rows 1 to 14, 19, 56, 57, 80, 81.

## Last changed
Ticket 146 (disconnect and new server reach the alerts check); PR #72 (stricter SMS senders, Home cache cipher, R8); PR #30 (wipe unsent captures on disconnect).
