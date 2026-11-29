# Alerts (Kotlin)
Purpose: phone notifications for the server's alerts (budget limits, bill reminders, weekly review, unusual spending). The app is sideloaded and may lack Google Play services, so there is no FCM: a WorkManager poll reads the unread list and posts system notifications. Runs without the Flutter UI.

## Files
- AlertsCore.kt: pure Kotlin, no Android types. `AlertParser` (the server's envelope, bad JSON gives null, rows without id, title or a readable date, and read rows, are skipped), `AlertPlanner` (newer than the watermark and not in the notified ids; newest 5 individually, the rest counted for one summary; the watermark moves to the newest new alert; at most 100 ids kept), `AlertsRunner` (fetch, plan, post, then remember; outcomes DONE, RETRY, STOP), and the `AlertsStore`, `AlertsHttp` and `AlertsNotifier` seams.
- AlertsWorker.kt: `UrlConnectionAlertsHttp` (GET, 15s and 30s timeouts, no redirects), `AlertsWorker` (`CoroutineWorker`; skips while the key needs reconnecting; RETRY becomes `Result.retry()`, everything else success) and `AlertsScheduler` (`enable`, `disable`, `resetForNewCredentials`; unique periodic work `alerts_poll`, 15 minutes, network connected, KEEP).
- AlertsNotifier.kt: `SystemAlertsNotifier` and the "alerts" channel (name "Alerts", default importance). Private on the lock screen with a public version titled "New alert", auto cancel, one group, a group summary, the tap `PendingIntent` (immutable).
- AlertsStorePrefs.kt: `PrefsAlertsStore`, plain SharedPreferences `alerts_state` (switch, watermark, notified ids; never alert text).
- AlertsLaunch.kt: holds the `OPEN_ALERTS` action a tap opened the app with until Dart asks (`takeLaunchAction`, once). `MainActivity` offers the intent in `onNewIntent` and in `onCreate` only on a fresh start.
- AlertsHostApiImpl.kt: Pigeon host API (`isEnabled`, `setEnabled`, `takeLaunchAction`). Asks for `POST_NOTIFICATIONS` on Android 13 and later (request code 4302, answered through `MainActivity.onRequestPermissionsResult` like the SMS permission); below 13 there is no prompt.
- AlertsApi.g.kt: generated; never edit.
- `res/drawable/ic_stat_alert.xml`: the status bar bell (flat white vector).

## Talks to
- Old web API (not available on Trace): `GET /api/integrations/notifications?unread=true&skip=0&limit=50`. Trace's API has no notifications feed, so `AlertsRunner` makes no request while `LegacyBackend.AVAILABLE` is false (it returns STOP). When a Trace route exists, repoint `AlertsCore.kt` and flip the flag. The request sends the session cookie as `Cookie` (plus `expo-origin`, `x-trace-client`), never `Authorization`.
- Flutter: Pigeon `AlertsHostApi` (`pigeons/alerts_api.dart`); Dart side is `lib/core/alerts.dart` and `lib/core/native/alerts_native.dart`.
- Android: WorkManager, NotificationManagerCompat, the manifest `POST_NOTIFICATIONS` permission.

## Rules and gotchas
- Off until the person switches it on in Settings. Switching on sets the watermark to now, so old unread alerts never flood the phone. A watermark of null (never on, or wiped) makes the worker do nothing and ask nothing.
- The watermark (alerts at the same millisecond count as new, the ids stop doubles) and ids advance only after the notifications are posted; ids stop doubles when a retry sees the same alerts. The watermark is compared with the server's `createdAt`, so a badly wrong phone clock can delay or repeat alerts.
- 401 or 404 stop quietly (no hard retry: the reconnect flow handles a dead key, an old server has no route); network, 408, 429 and 5xx retry with WorkManager's default backoff; other 4xx is quiet success.
- If the phone blocks notifications (`areNotificationsEnabled()` false) nothing is posted and nothing is marked seen, so they show (5 at most, then a summary) once notifications are allowed again.
- Alert text can hold amounts: private on the lock screen, public version says only "New alert". Never log alert text, the key or the URL. The tap intent carries no alert data.
- `disable` (switch off, Disconnect via `clearCredentials`) cancels the work, wipes the memory and removes posted notifications. The server is multi-user, so a new key can be another account on the same server: the memory carries a `KeyFingerprint` (first 8 bytes of SHA-256 of the key, never the key). `setCredentials` with any changed key or URL restarts from now (switch stays on), and each poll compares the fingerprint and does the same, posting nothing, if it differs.
- Reboot: WorkManager keeps periodic work across reboots by itself, so `BootReceiver` does nothing for alerts.
- Release builds use R8; the worker is found by WorkManager through its class name, keep it if classes disappear.

## Tests
- `android/app/src/test/kotlin/com/trace/app/alerts/AlertsCoreTest.kt`: parser, planner (watermark, dedupe, cap of 5 and summary, 100 ids), runner outcomes (401, 404, 5xx, network, other 4xx, bad JSON, never switched on). Run `(cd android && ./gradlew testDebugUnitTest)`.
- Dart: `test/alerts_test.dart`. Device: `docs/qa-matrix.md` rows 201 to 207.

## Last changed
Ticket 146 (phone notifications for alerts).

## Known limits
- A run already fetching when the person switches off can still post once and write its memory after the wipe. The 15 minute spacing makes this rare.
- `setEnabled(true)` waits for the permission answer with no timeout.
