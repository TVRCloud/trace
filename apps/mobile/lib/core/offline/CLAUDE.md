# Offline saves
Purpose: saves that survive a weak or dropped connection (ticket 56, ADR 0032): the one save helper every write sheet uses, the encrypted pending list sent when the connection is back, drafts that survive an app kill, and the offline flag behind the shell's banner.

## Files
- save_runner.dart: `SaveRunner` (`saveRunnerProvider`) and its results `Saved`, `SaveOffline` (`writes` to queue, `unknown` after a timeout), `SaveConflict` (`current`), `SaveFailed` (`message`, fixed copy). Retries network errors, timeouts, 429 (waits `Retry-After`) and 5xx 3 times (1, 2, 4 s plus up to 400 ms jitter) with the same request, cuts each try at what is left of about 25 s, calls `onSlow` after 3 s ("Weak connection, still saving…"), catches every error. `deleting: true` makes NOT_FOUND a success; a retried edit answered 409 with exactly what it sent is a success. `orThrow` for call sites that keep their own try/catch.
- write_recorder.dart: `WriteRecorder` (zone value: `ReviewApi._send` records every write made inside a save, and `keyFor` keeps one Idempotency-Key per write across tries), `RecordedWrite` (method, path, body, Idempotency-Key, extra headers such as `X-Base-Updated-At`), `sentMatchesCurrent`.
- pending_writes.dart: `PendingWrites` (`pendingWritesProvider`), `PendingWrite`, `PendingStatus`, `entityIdOf`. `add` (dependencies worked out from every id the write names), `flush` (oldest first; a write whose row is still waiting waits; one whose row failed fails with it; network, 401, 403, 429, 5xx stop the run; 404 on DELETE and a matching 409 are done; another 409 is "Changed on another device"; other 4xx "Couldn't save, tap to fix"), `retry`, `remove`, `wipe`, `load(force:)`. Sends on connectivity return, app resume (app.dart), app start, an offline probe (15 s, 30 s, 60 s, then 2 min) and the native WorkManager job.
- offline_native.dart: `OfflineNative` (`offlineNativeProvider`): `ChannelOfflineNative` (`trace/offline`, `OfflineChannel.kt`; falls back to memory without the native side) and `MemoryOfflineNative` (tests). Pending list load, save, clear; schedule and cancel the job; the send lease; `setSessionData`.
- drafts.dart: `DraftStore` (`draftStoreProvider`): sheet values encrypted with `CaptureNative.encryptCache` (the home cache key) in prefs under `draft.v1.<name>`, debounced 400 ms; nothing kept without the Keystore. `newTransactionDraft`.
- connectivity.dart: `connectivityProvider` (true while offline), driven by the `reviewApiProvider` interceptor: a network error or timeout sets it, any answer clears it.
- resume_gate.dart: `ResumeGate`: a resume refreshes only after a real paused or hidden, and at most once per 90 s (app.dart).

## Talks to
- `lib/core/api/review_api.dart` (records writes, reuses keys, `request(headers:)`), `lib/core/providers.dart` (`reviewApiProvider` interceptor, `sessionProvider`), `lib/core/realtime/realtime_dispatcher.dart` (refresh after a send), `lib/core/auth/session.dart` (sign-out, account deletion and another account wipe the list and drafts).
- Native: `android/.../OfflineChannel.kt` and `android/.../pending/` (encrypted file, WorkManager job `pending_writes`).
- UI: `lib/shared/offline_banner.dart` ("Sending…", "Couldn't save, tap to fix", the offline line), the write sheets (see each feature's `CLAUDE.md`).

## Rules and gotchas
- A save that fails for want of a connection is never shown as failed: the sheet keeps the values and offers "Save when connection is back". Deletes and archives are never queued (states.md section 4).
- Queue exactly `SaveOffline.writes`: same id, same body, same key, same base header. Never rebuild a request for the list.
- The list and drafts hold amounts and names: Keystore-encrypted only, never plain prefs, never logged. Wiped on sign-out, delete account and when another account signs in.
- Never write or clear the stored list before a read of it succeeded in this run (`_loaded`): an unread file may hold saves this run has not seen. A failed read (`PlatformException` from the channel: IO, a busy Keystore) is tried again by the next `load()`; `add` tries once more itself, and if the read still fails keeps the new save in memory only (`keptOnPhone` false) and merges it behind the stored ones, dependencies worked out again, once a read works. An app kill before then loses only that one save, never the stored list. `wipe` counts as read.
- The Dart list shape is read by Kotlin `PendingRunner`: change both together (`{v:1, items:[{id, kind, label, writes, sent, createdAt, entityId, dependsOn, status, error, draft, current}]}`).
- `ref` in a sheet's `dispose` is not allowed: keep the `DraftStore` in a field from `initState`.

## Tests
- `test/offline_saves_test.dart` (runner: retry with the same id and key, timeout unknown, budget, delete 404 and 204, base header and conflict, settled edit, 429 Retry-After, every error caught, slow; request id; re-auth retry and shared sheet; session cache cookie and connectivity; pending list persistence, order, dependencies, failure, wipe, a failed start-up read never overwriting the stored list; drafts; resume gate; config dedupe; accounts loader).
- Kotlin: `android/app/src/test/kotlin/com/trace/app/pending/PendingRunnerTest.kt`, `PendingFileTest.kt` (what deletes the file and what keeps it).
- `docs/qa-matrix.md` rows 284 to 290.

## Last changed
Review fix: a failed read of the pending list no longer lets the next save overwrite it (Dart `_loaded`, Kotlin `PendingFile`). Ticket 56 (new: saves that survive a weak connection, drafts, offline banner, session cache cookie, traffic audit H4).
