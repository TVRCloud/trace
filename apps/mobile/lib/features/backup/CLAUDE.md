# Backup
Purpose: make one encrypted backup file of the person's data and read one back in. Opened from Settings > Backup and restore (`/settings/backup`).

## Files
- backup_screen.dart: `BackupScreen` (keeps the window out of screenshots with `secureWindowProvider` while it is open; `DetailScaffold`; a Keep a copy slab with Back up now, a Restore from a file slab that picks a file, one footnote on what is and is not in a backup). Shows the picker's problem inline and a line after a restore.
- backup_sheet.dart: `showBackupSheet` over `BackupSheet`: two steps in one sheet. The form (passphrase typed twice, a strength meter, what is and is not in the file, Make backup) and the result (a padlock that closes once, the rows counting up, a line per kind, rows left out, the server's warnings, Share backup file). `backupFileName`.
- restore_sheet.dart: `showRestoreSheet` over `RestoreSheet`: three steps. The passphrase for the picked file (Check backup runs a dry run), a Preview of what would be added with the server's warnings (Restore N rows), then Restored. A line says when the restore will set the base currency. One idempotency key per sheet covers the real restore, a timeout keeps it for the retry and says the restore may still be running. After a restore it asks the realtime dispatcher for a full refresh.
- passphrase_field.dart: `PassphraseField` (hidden, reveal button, no suggestions, no keyboard learning, no autofill), `StrengthMeter`, `passphraseStrength` (length, a bonus for several words).
- count_rows.dart: `CountFigure` (a whole number counting up), `MadeRows` (a backup just made), `RestoreRows` (to add and already here per kind; stacks at large text).
- step_body.dart: `StepBody` (content scrolls under a fade, the action stays pinned below).
- Data: `lib/core/backup.dart` (`backupApiProvider`, `BackupFiles` seam with `DeviceBackupFiles`: file_picker, share_plus and path_provider; its cache folder and share call can be injected, `sweepStale` runs before each share, and when the app starts `wipePrivateFiles(olderThan: 24 h)` in `lib/core/private_files.dart` removes leftovers a day old (everything goes on Disconnect)), `lib/core/api/backup_api.dart`, `lib/core/offload.dart` (`offload`, work on another isolate) and `lib/core/secure_window.dart` (`FLAG_SECURE`, native `SecureWindowChannel.kt`).

## Talks to
- Web API: `POST /api/integrations/backup` and `POST /api/integrations/backup/restore` (web `src/lib/backup-service.ts`, `docs/backup.md`, `docs/api-contracts.md`).
- Route `/settings/backup`, pushed on the root navigator from a row in Settings.
- Realtime: none; a restore asks `realtimeDispatcherProvider` for a full refresh so Home, Activity, budgets and the rest reload.

## Rules and gotchas
- The passphrase lives only in text boxes, is cleared when the sheet closes (the listeners are removed first: clearing notifies them and the state is gone) and is never logged, stored, put in a provider or shown in an error. Errors come from `backupErrorText`: fixed sentences chosen by the server's `reason` (`unreadable` says the passphrase does not open the file or the file changed, never which), never the server's text.
- A restore only adds. The Preview says so; nothing changes until Restore. `toCreate` of 0 offers Close only.
- The file is size-checked (about 4 MB) before it is read and must be an object with `format: expense-tracker-backup`; the picker's cache copy is cleared after the read. The temporary file made for sharing lives in the app cache and is NOT removed when the sheet closes (the receiving app may still read it): the next share and the start-up sweep remove it. Share can be tapped again if the share sheet is closed.
- JSON work is kept off the UI isolate through `offload`, but not all of it: the picked file's bytes are turned into text and checked on another isolate (`parseBackupBytes`; only the text and the made-at time come back, the decoded JSON is not kept), the made file is written out there, any answer past 200,000 characters is decoded there (in `ReviewApi`), and the restore body is built as text around the file's own text. Still on the UI isolate: reading the picked file's bytes, and Dio's UTF-8 encode of the request text and decode of the response body to a string (memory copies, not JSON parsing). Calls use `ReviewApi.request(receiveTimeout: 65 s)`, longer than the server's 50 second job cut-off. Widget tests switch `offloadToIsolate` off (a real isolate never finishes under the fake clock); `group('off the UI isolate')` keeps it on.
- Errors: a job the server cuts off (`INTERNAL_ERROR` with reason `timeout`) and the phone giving up (`TIMEOUT`) say the backup took too long, and for a restore that it may still be running; a 4xx `timeout` is the upload being too slow. A 413 on a restore is the file being too big for the server; on a backup it points to the CSV export. `BASE_CURRENCY_MISMATCH` and `BASE_CURRENCY_UNKNOWN` (an older backup that does not record its currency) have their own words; any unknown code gets generic words.
- 404 that is not the API's own NOT_FOUND is an old server: "Update the server". 413 (too big for one backup) points to the CSV export and is not retried. Rate limits and a busy server say to wait.
- `BackupSheet` holds `ref.read(backupFilesProvider)` in `initState`; `ref` cannot be read in `dispose`.
- At 200% text the Restore card is below the fold of a lazy list; tests scroll with `hitTestable`.

## Tests
- `test/backup_test.dart` (the file check from text and bytes, error words, strength, the API requests, the screen and both sheets at 1x and 2x text in both themes, every step of both flows, retry with one key, wrong passphrase, old server, nothing-new, refresh after restore), fakes in `test/helpers/backup_fakes.dart`.
- `docs/qa-matrix.md` rows 119 and 120.

## Last changed
Ticket 154 (no Alerts bell: a Settings page); Ticket 64 (the `holdings` kind, "Investments", is listed in `backupKinds`; the file text names investments; older backups without holdings read as before; a restore never brings back archived holdings). Phase 6 ticket 60 (Encrypted backup and restore).
