# Security notes

What protects user data in this app, and the checks to run before a Play upload.
It is the source for the privacy policy and the Data safety form
(`docs/play/`); keep them in step.

## Controls in the app

| Area | Control | Where |
| --- | --- | --- |
| Transport | HTTPS only; cleartext blocked; system CAs only | `AndroidManifest.xml`, `res/xml/network_security_config.xml`, Connect rejects `http://` |
| Message storage | AES-GCM with a non-exportable Android Keystore key; text erased on server ack (kept on the phone only for a Review item, until it is finished, 30 days at most, and for the unmatched log, 90 days and 200 rows, ADR 0027), failed rows after 7 days, log rows after 30 days | `Secure.kt`, `Outbox.kt`, `OutboxRepository.kt` |
| API key | Encrypted preferences; Dart only ever sees the last 4 characters | `Secure.kt`, `pigeons/capture_api.dart` |
| Privacy gate | OTPs, personal senders, non-payment texts and unpicked apps dropped before storage; only counts of skips are kept | `CaptureFilter.kt` |
| Original messages | Shown only on the phone: in the Review sheets and in Settings > Unmatched messages, read through Pigeon from the Keystore-encrypted outbox. The server never gets the text. A shared copy of the unmatched log is masked (balances, long numbers, masked-account digits, codes) | `lib/core/kept_messages.dart`, `lib/core/mask_message.dart`, `OutboxRepository.kt` |
| Logging | Message text, sender and key are never logged; no analytics or crash SDK | README, code review |
| App lock | Optional. Fingerprint, face or the phone's screen lock (`local_auth`, device credential fallback) before the app opens and after it has been in the background for the chosen time (immediately, 1 or 5 minutes) or when the screen turns off (the app listens for `ACTION_SCREEN_OFF` only for this). "Lock now" in Settings locks at once. Turning it on first proves the person can pass it; if the phone's screen lock is later removed the app opens rather than locking the owner out. The app underneath is hidden from screen readers while locked. No biometric data is read or stored by the app | `core/app_lock.dart`, `features/lock/lock_screen.dart`, Settings > Privacy |
| Recent apps | A plain cover replaces the screen in the recent apps list and while backgrounded (Settings > Privacy) | `app.dart` |
| Home cache | Balances and recent transactions are stored AES-GCM encrypted with a separate non-exportable Keystore key (`home_cache_key`); decrypted once at launch into memory. An old plain copy is migrated and deleted. If the Keystore fails nothing is written (no plain fallback) | `core/home.dart`, `CaptureHostApiImpl.encryptCache` |
| Release build | R8 shrinks and renames the Kotlin side; Dart is built with `--obfuscate`. Symbols are kept per release (`docs/release.md`) | `build.gradle.kts`, `proguard-rules.pro`, `scripts/build_release.sh` |
| SMS senders | Known bank and payment headers and the person's own list only. A header that merely looks like `XX-NAME` is accepted only after the person turns on "Accept any bank-style sender" (off by default) | `CaptureFilter.kt`, Settings > Extra SMS senders |
| Receipt photos | Taken through `image_picker`'s camera intent or picked through the system photo picker; no permission was added for it (the app already declares CAMERA for the QR scanner; how Android prompts on first use is to be checked on a device, QA row 125). No storage permission, no gallery scan. Held in memory only by the app: shrunk off the main isolate, uploaded to the server (which stores them encrypted, readable only with the API key), shown from memory, never written to the app's files or logged. `image_picker` itself leaves a copy in the cache folder (a gallery pick in a folder named by a UUID, the resized copy as `scaled_*`, a camera photo named by a UUID): the app deletes the file it is handed right after reading it, only when that path is inside the app's cache folder (a photo from the person's own storage is never touched), and the other copies of those exact shapes are removed at start-up (once a day old) and on Disconnect (`wipePrivateFiles`; a UUID-named folder counts only when it holds that one image file). Thumbnails decode at thumbnail size | `lib/core/txn_extras.dart`, `lib/features/txn_extras/` |
| Backups | Cloud backup and device transfer disabled for every domain | `data_extraction_rules.xml`, `allowBackup=false` |
| Components | SMS receiver and notification listener ship **disabled** and are enabled only when the user turns capture on; receiver requires `BROADCAST_SMS`, listener requires `BIND_NOTIFICATION_LISTENER_SERVICE`; only the launcher activity and those two are exported | manifest |
| Permissions | `RECEIVE_SMS` only (no read/send); camera on demand; `USE_BIOMETRIC` (normal permission, for the app lock); `VIBRATE` (normal permission, for haptics); `POST_NOTIFICATIONS` (Android 13 and later, asked only after the Alerts rationale screen, to show alerts as phone notifications; lock screen shows "New alert" only); no `QUERY_ALL_PACKAGES`; no battery-exemption permission | manifest, `docs/play/permissions-declaration.md` |
| Idempotency | Uploads carry an idempotency key; a 401 pauses uploads and asks to reconnect instead of retrying | `Upload.kt`, `UploadPolicy.kt` |

## Backup and restore

Settings > Backup and restore (`lib/features/backup/`) makes one encrypted file of the person's data on the server and reads one back in. The server does the encryption (scrypt and AES-256-GCM, `docs/backup.md` in the web repo has the threat model); the app only carries the passphrase and the file.

- The passphrase is typed into a hidden box (no suggestions, no keyboard learning, no autofill) and sent in the body of one request. It is never stored, never put in a provider or a route, never logged and never put in an error message: failures map to fixed sentences by the server's `reason` code, not by its text. The text boxes are emptied when the sheet closes.
- The file is opaque. To hand it to the share sheet it is written to a temporary folder in the app's own cache (private to this app on Android, never shared storage). It is not removed when the sheet closes, because the app it was shared with may still be reading it; it is removed by the next share and by a sweep every time the app starts (`DeviceBackupFiles.sweepStale`), so it can outlive the sheet by at most until the app is next opened. A picked file is read once, size-checked first (at most about 4 MB), and the picker's cache copy is cleared. The app keeps no other copy of either.
- While the Backup and restore screen is open the window is marked `FLAG_SECURE` (`SecureWindowChannel.kt`, set when the screen opens and cleared when it closes), so a passphrase on show and the backup summary stay out of screenshots, screen recordings and the recent apps picture.
- The JSON of a backup (up to 4 MB) is parsed and checked on another isolate (`lib/core/offload.dart`) so the screen does not freeze; only plain memory copies of the text (reading the file, Dio's UTF-8 encode and decode) stay on the main isolate.
- A restore only adds rows. It runs a check first (a dry run that writes nothing) and the person confirms what would be added. The real restore carries one idempotency key per action, so a retry after a dropped answer is applied once.
- Losing the passphrase means losing the backup: nobody, including the server, can open the file. The screens say so before the file is made.
- Not in a backup: the API key, sessions and the captured bank messages.

## Home screen widget

The "Left today" widget (`android/.../widget/`, `lib/core/widget_sync.dart`) shows a figure on the home screen, which anyone holding an unlocked phone can see, so what it holds and shows is deliberately small.

- The widget itself never holds the API key. The app writes a snapshot (left today, the daily limit, today's and this month's spending, the currency code, when the numbers came from the server, the local day, and the Hide balance flag) whenever Home data comes from the server. Native stores it encrypted (AES-GCM, a non-exportable Keystore key, the same cipher as the Home cache), never as plain text; if the Keystore cannot encrypt, nothing is stored.
- While hide balance (now or "on open") is on, the widget shows no amount at all: "••••" and "Hidden by Hide balance". The flag is rewritten the moment the setting changes. The app lock does not hide widget amounts: widgets show amounts while the app lock is on, by the owner's choice (a widget exists to be read without opening the app), and Hide balance is the way to hide them. If the widget was never told the Hide balance flag (an update, the app not opened yet) it fails closed: no amount, and it says "Open the app once to set up"; the app writes the flag at every start.
- Numbers older than 24 hours, or a "left today" figure written on an earlier local day, are not shown ("Open the app to refresh"). A clock set back is treated the same way.
- Disconnect and a new key delete the snapshot (the widget then says "Not connected"); removing the last widget deletes it too.
- The Add button opens the app with a fixed action and nothing else: no amount or account travels in the intent. The app is behind its lock screen if the lock is on, and the add sheet opens only after the unlock and only while signed in.
- `MainActivity` is exported, so any app can send it the same fixed Add action. That is accepted: it can only ask the app to open its add sheet, which waits for the unlock and a signed-in session, and it is dropped when signed out. No data goes in or out through it.
- Without the app running, a WorkManager job (`WidgetRefreshWorker`, every 30 minutes, once when a widget is added, once after midnight, network required) reads the saved key and asks the server's own Home and currencies routes over the same HTTPS rules as the alerts check, only when a data widget is placed. It writes the same encrypted snapshots. It makes no other request and sends nothing but the key as a bearer token.
- A small plain file (`widget_meta`) holds what that job needs while the app is closed: the Hide balance flag last written by the app, the base currency code, and a one-way mark of the key (first 8 bytes of its SHA-256, as the alerts check does; never the key). No amount, merchant or name. An unknown flag makes the job write the widgets without amounts ("Open the app once to set up"), so numbers fetched before the app has ever written the flag are never drawn. A different key wipes every snapshot and this file before anything is fetched; Disconnect cancels the job and wipes both. A 401 clears the widgets to "Not connected" and stops the job until the app reconnects.
- Nothing about the widget or the refresh is logged.
- Not covered: a person who can read the phone's screen while the widget shows the figure (that is what the widget is for: turn on hide balance to hide it); a rooted phone.

## In-app updates (sideload only)

The app can download and install a newer version of itself (`docs/updates.md`). The release list and download link come from the Expense Tracker backend (server-side read-only GitHub token, never on the phone). The file is fetched over HTTPS from a short-lived signed URL with no credentials, its SHA-256 is checked (an update with no hash from the server is refused). The link and every redirect hop must be `https://` on the default port with no credentials, not a raw IP address, and on the person's own server or GitHub (`github.com`, `*.githubusercontent.com`); redirects are followed by hand, at most three, and a hop that fails the rule is never requested (`core/update.dart`), and Android's installer requires the same signing key and asks the person to confirm. The installer only accepts files in the app's private update folder. `REQUEST_INSTALL_PACKAGES` is the cost: this build must not go to Google Play.

## Before every Play upload

1. Build with the real upload key: `bundleRelease` fails without
   `android/key.properties` (Play rejects debug-signed bundles). Enrol in
   **Play App Signing**.
2. Target SDK meets Play's current requirement (`flutter.targetSdkVersion`;
   check the Play Console "Target API level" notice).
3. `aapt2 dump xmltree` on the release manifest: `usesCleartextTraffic=false`,
   `allowBackup=false`, receiver/listener `enabled=false`, no debuggable flag,
   no extra permissions.
4. `flutter analyze`, `flutter test`, `(cd android && ./gradlew testDebugUnitTest)`.
5. `flutter pub outdated` and review advisories for `dio`, `mobile_scanner`,
   `shared_preferences`, WorkManager, Room and `security-crypto`. Last run
   (see "Dependency review" below): every security-relevant dependency was on
   its latest release.
6. Privacy policy URL live and linked in the Play listing and reachable from the
   app; Data safety form matches `docs/play/data-safety.md`.
7. Run `docs/qa-matrix.md` on a physical device, including the disclosure
   screens and "Disconnect clears everything" (the key, the Home copy, search history, the base currency, every list
   and photo held in memory, and the files made for sharing: the share sheet's own copies, CSV exports and backups in the cache
   folder, and `image_picker`'s copies of receipt photos; these are also removed at start-up once a day old, and a file
   just shared stays until then because the receiving app may still be reading it).

## Known gaps (do these next)

- Link the hosted privacy policy from Settings > About (needs `url_launcher` and
  the final URL).
- A `FLAG_SECURE` option for the rest of the app (it is set today only on the Backup and restore screen); the recents cover is a Flutter overlay and some phones may still snapshot the real screen.
- Certificate pinning is deliberately off: the server is user-chosen, so there is
  no fixed host to pin.

## Design decisions

- **Keystore keys are not bound to user authentication.** `setUserAuthenticationRequired(true)` would make the capture key unusable while the phone is locked or between unlocks, and SMS capture and the upload worker run in the background with nobody present: every capture would fail to encrypt and uploads could not decrypt. So the app lock protects the UI only, not the data at rest. Data at rest is protected by the non-exportable keys, app-private storage, no backups and the Android screen lock. Revisit only if capture moves to "queue until unlock".
- **`androidx.security:security-crypto` 1.1.0 is deprecated** with no AndroidX successor, but it is the latest release. It stores the server URL and API key. Replacing it means a custom Keystore-wrapped store plus a one-time migration of existing credentials; deliberately not done in a security patch release.

## Dependency review

Checked 2026-10-23: Room 2.8.5, WorkManager 2.12.0 and security-crypto 1.1.0 are the latest releases; `dio`, `mobile_scanner`, `shared_preferences`, `local_auth` and `crypto` are on their latest versions. Being on the latest release means any published fix is included; this is a version check, not a CVE database audit. Only `go_router`, `lucide_icons_flutter` and dev tooling are behind. Re-run before each Play upload.

## Reporting a vulnerability

Use GitHub private vulnerability reporting: Security tab > Report a vulnerability on
https://github.com/TVRCloud/expense-tracker-mobile/security/advisories/new.
Please do not file public issues for vulnerabilities.
