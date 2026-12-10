# Pending writes (Kotlin)
Purpose: send the saves the person kept with "Save when connection is back" (ticket 56, ADR 0032) while the app is closed, and keep the list encrypted on the phone.

## Files
- PendingCore.kt: pure Kotlin. `PendingRunner` (oldest first; waits for a row another entry makes; skips failed entries; 2xx, DELETE 404 and a 409 whose `current` holds every sent field are done; another 409 is `CHANGED` with `current` kept; other 4xx `FIX`; network, 408, 429, 5xx ask for a retry; 401 and 403 stop quietly), `PendingHttp`, `PendingHttpResult`.
- PendingWrites.kt: `PendingStore` (one file `pending_writes.bin` in no-backup storage, AES-GCM with the Keystore key `pending_writes_key`, written through a temp file; a 90 s send lease in plain prefs `pending_writes_meta` holding only the owner and a time), `UrlConnectionPendingHttp` (8 s connect, 15 s read, no redirects, the session cookie, `expo-origin`, `x-trace-client`, the saved Idempotency-Key and `X-Base-Updated-At`), `PendingWritesWorker`, `PendingScheduler` (unique work `pending_writes`, KEEP, network connected, exponential backoff from 30 s).
- `../OfflineChannel.kt` (package root): the `trace/offline` method channel for Dart (load, save, clear, schedule, cancel, lease, release, `setSessionData`).

## Talks to
- Dart: `lib/core/offline/pending_writes.dart` owns the list's shape; `lib/core/offline/offline_native.dart` is the channel client.
- `capture/Secure.kt` (`SecureCreds.cookieHeader`: the session token plus the session cache cookie), `capture/CaptureHostApiImpl.kt` (`clearCredentials` cancels the job and clears the list).
- API: whatever paths the saved writes name (`/api/transactions`, `/api/accounts`, `/api/budgets`, `/api/recurring`, `/api/categories`, `/api/settings`).

## Rules and gotchas
- Never log a body, a URL with an id, the cookie or the list: they hold amounts and names.
- Dart and the job never send at once: both take the lease first; the job retries while the app holds it.
- A damaged file or a lost Keystore key reads as an empty list (the file is deleted), never as plain text.

## Tests
- `android/app/src/test/kotlin/com/trace/app/pending/PendingRunnerTest.kt`. Run `(cd android && ./gradlew testDebugUnitTest)`.
- `docs/qa-matrix.md` row 286.

## Last changed
Ticket 56 (new).
