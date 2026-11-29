# In-app updates

The app is sideloaded, so it updates itself from its own GitHub releases. The
repo is private and a token must never live inside an APK, so the phone asks
the Expense Tracker backend, which reads the releases and hands out a
short-lived download link.

```
phone ── GET /api/integrations/app-update ───────────────► backend ── GitHub API (server-side token)
phone ◄─ { latest: { version, build, notes, size, sha256 } }
phone ── GET /api/integrations/app-update/download ──────► backend ── asset redirect
phone ◄─ { url: signed, expires in minutes }
phone ── GET <signed url> (no credentials) ───────────────► GitHub storage
phone: verify SHA-256 → PackageInstaller → Android asks "Update this app?"
```

Backend side (web repo): `src/lib/app-update.ts` and the two routes under
`src/app/api/integrations/app-update/`. It needs two env vars on the server:
`APP_RELEASES_REPO` (default `TVRCloud/expense-tracker-mobile`) and
`APP_RELEASES_TOKEN` (a fine-grained GitHub token with read-only Contents
access to that one repo). Without the token the app simply never sees an
update.

## What the app does

| Step | Detail | Code |
| --- | --- | --- |
| Check | On launch and on resume, at most every 12 hours, and on demand from Settings > About > Check for updates. Only while connected. A failed automatic check is silent. | `core/update.dart` `AppUpdate.check` |
| Compare | The release's `build` (Android versionCode, the number after `+`) against this app's. Newer means an update. Older servers (no endpoint) mean none. | `buildOf`, `ReviewApi.latestRelease` |
| Offer | A Home banner and the update sheet: version, size, release notes. "Not now" hides the banner until a newer build exists. | `features/update/update_sheet.dart` |
| Permission | First time, Android must allow installs from this app ("Install unknown apps"). The sheet explains it and opens the right settings page, and carries on when the person returns. | `UpdatePhase.needsPermission` |
| Download | HTTPS, from the signed URL, with no API key sent to that host. Progress and Cancel. | `downloaderProvider` |
| Verify | SHA-256 of the file against the release's. A mismatch deletes the file and nothing is installed. | `AppUpdate.install` |
| Install | The file goes to Android's `PackageInstaller`; Android shows its own confirmation. The APK must be signed with the same key as the installed app (Android enforces it). | `update/UpdateInstaller.kt` |

## Cleanup

Nothing is left behind, and nothing the person owns is touched.

- The downloaded APK is deleted the moment the installer has its own copy, and also on every failure (bad checksum, cancelled download, failed install).
- On the first launch of a new build the app removes anything left in the update folder (for example after a crash during install), clears the update-check timestamp and a "Not now" for a build that is now installed, and shows a one-time "Updated to version x.y.z" toast (not a card; it does not stay on Home).
- Captures waiting to upload, credentials, settings and the saved Home numbers are kept. Android keeps the app's data across an update.
- The update folder is the app's private cache, so Android can also reclaim it any time.

## Security notes

- The installer only accepts a file inside the update folder (the path is checked), so the Dart side cannot point it at another file.
- Unknown-source installs are an Android permission the person grants once and can revoke in system Settings. `REQUEST_INSTALL_PACKAGES` is why this app cannot be published on Google Play; this app is sideload-only.
- The server token is read-only and limited to the releases repo; it never reaches the phone.
- The download URL is signed by GitHub and expires within minutes.

## Releasing so the app can find it

CI (`.github/workflows/release.yml`) already tags `vMAJOR.MINOR.PATCH+BUILD`, attaches one `.apk` and generates notes. The backend parses exactly that: a tag that does not look like `v1.2.3+45`, a draft or prerelease, or a release without an `.apk` is ignored. GitHub reports each asset's SHA-256; the app uses it when present.

## Manual QA

| # | Scenario | Steps | Expected |
| --- | --- | --- | --- |
| U1 | No update | Settings > About > Check for updates on the newest build | "You're up to date" |
| U2 | Update appears | Publish a release with a higher build; open the app after 12 h or press Check | Home banner "Update available", Settings row flagged |
| U3 | Not now | Open the banner, press Not now | Banner gone; returns for a still newer build |
| U4 | First install | Fresh phone setting: press Download and install | Sheet explains the permission and opens the right settings page; after allowing and returning it offers the download again |
| U5 | Install | Download and install | Progress, then Android's "Update this app?"; after confirming, the app reopens on the new version with an "Updated to version x.y.z" toast that goes away by itself and does not return |
| U6 | Cleanup | After U5, check Settings > Apps > Storage / the cache | No leftover APK; captures, key and settings intact |
| U7 | Cancel | Cancel mid-download | Back to the offer; file removed |
| U8 | Offline | Press Check with no network | "Couldn't check" with a retry; nothing else breaks |
| U9 | Wrong key | Build a release signed with another key | Android refuses; the sheet explains that the key differs |
| U10 | Old server | Point at a server without the endpoint | No banner, no errors |
