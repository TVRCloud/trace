# Update sheet
Purpose: the in-app update UI (what is new, permission step, download, verify, install).

## Files
- update_sheet.dart: `showUpdateSheet` and `UpdateSheet`; renders each `UpdatePhase` in plain words.
- updated_toast.dart: `UpdatedToast`, draws nothing; shows "Updated to version x.y.z" as a toast once on the first launch of a new build.

## Talks to
- Providers: `appUpdateProvider`, `currentBuildProvider`, `justUpdatedProvider` (`lib/core/update.dart`; `take()` gives the note once per run). Logic lives in `AppUpdate`, not here.
- Native: Pigeon `UpdateHostApi` (`pigeons/update_api.dart`), Kotlin `update/UpdateInstaller.kt`.
- Web API: `GET /api/integrations/app-update`, `GET /api/integrations/app-update/download`.
- The "Updated to version" note is a toast, never a card or a setting: it is cleared from storage when first read and `take()` hands it out once, so it cannot come back.
- Opened from the Home banner and Settings > About > Check for updates.

## Rules and gotchas
- Nothing installs without the person pressing the button, and nothing runs when not connected.
- Before the download button the sheet says why Android asks to allow installs and that the file is checked against a server fingerprint.
- The sheet must fit at large text in every phase (tested).
- Full flow, cleanup and security notes: `docs/updates.md`. This build must not go to Google Play.

## Tests
- `test/updated_toast_test.dart` (shown once, cleared, silent without an update), `test/update_test.dart` (check, install, banner, cleanup, sheet at large text), `test/api_client_test.dart` (app update group).
- `docs/qa-matrix.md` row 68. Manual rows U1 to U10 are in `docs/updates.md`.

## Last changed
PR #75 (update note is a toast); PR #73 (why install permission); PR #17 (in-app update).
