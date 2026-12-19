# Update sheet
Purpose: the in-app update UI (what is new, permission step, download, verify, install).

## Files
- update_sheet.dart: `showUpdateSheet` and `UpdateSheet`; renders each `UpdatePhase` in plain words.
- update_notes.dart: `UpdateNotes`, the "What's new" block: headline, highlights, and the full notes inline behind "See all changes" (no inner scroll; the sheet's list scrolls). No highlights: a 4-line preview with "Show more".
- change_notes.dart: `parseChangeNotes`, pure: turns changelog markdown into plain sections (drops the version line, renames headings, strips commit links, links, scope and bold).
- updated_toast.dart: `UpdatedToast`, draws nothing; shows "Updated to version x.y.z" as a toast once on the first launch of a new build.

## Talks to
- Providers: `appUpdateProvider`, `currentBuildProvider`, `justUpdatedProvider` (`lib/core/update.dart`; `take()` gives the note once per run). Logic lives in `AppUpdate`, not here.
- Native: Pigeon `UpdateHostApi` (`pigeons/update_api.dart`), Kotlin `update/UpdateInstaller.kt`.
- Trace API: `GET /api/app/update` (public) answers `{ latest: { version, build, notes, size, sha256, url, publishedAt } | null }`; `url` is a direct `github.com` asset link, so there is no signed-link step (`ReviewApi.latestRelease`, `lib/core/update_models.dart`).
- The "Updated to version" note is a toast, never a card or a setting: it is cleared from storage when first read and `take()` hands it out once, so it cannot come back.
- Opened from the Home banner and Profile > About > Check for updates.

## Rules and gotchas
- Nothing installs without the person pressing the button, and nothing runs when signed out.
- Before the download button the sheet says why Android asks to allow installs and that the file is checked against the release's fingerprint (when GitHub reports one).
- The sheet must fit at large text in every phase (tested).
- The APK comes from the release `url` only if its host is `github.com` or `githubusercontent.com` (every redirect hop checked). A release with no `sha256` installs unverified (Android still checks the signing key).
- Full flow, cleanup and security notes: `docs/updates.md`. This build must not go to Google Play.
- No layout shift while checking: `_ReleaseSkeleton` (in `update_sheet.dart`) replaces the centred spinner with the release body's shape (icon row, "What's new" with a headline and three bullets, the install note, the install button, which grows when its label wraps, and Not now), each text's lines counted from a sample at the real width, so the shrink-wrapped sheet keeps its height when the release arrives. `UpdateNotes` is unchanged: the notes still show inline with no inner scroll.

## Tests
- `test/updated_toast_test.dart` (shown once, cleared, silent without an update), `test/change_notes_test.dart` (the parser), `test/update_test.dart` (check, install, banner, cleanup, sheet at large text), `test/api_client_test.dart` (app update group).
- `docs/qa-matrix.md` row 68. Manual rows U1 to U10 are in `docs/updates.md`.
- An update whose release has no SHA-256 digest is refused before anything is downloaded ("This update can't be verified, so it was not installed. Try again later."); only the digest GitHub reports is used (the workflow publishes no checksum file).
- `test/no_shift_lists_test.dart` (the sheet is as tall before and after the release arrives).

## Last changed
Spacing re-audit R9: "See all changes" / "Show more" use `inlineLinkStyle` (start edge, on the notes text column).
HIG audit wave 2 (H15): no header Done (the header has no action, so it cannot change height between states at large text); one way out in the body: "Not now" (idle, failed, install permission), "Cancel download" (downloading), "Close" (up to date, check failed); Lucide icons.
The Trace API flow (no backend token, no signed link); PR #75 (update note is a toast); PR #73 (why install permission); PR #17 (in-app update).

Type: the install button label is plain `labelLarge` (no 16 override); the sheet measures it with the same role.

Sheets (spacing group 4): the update sheet keeps Done right only; body padding top 0 under the header's 16.
