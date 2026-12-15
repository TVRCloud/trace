# In-app updates

The app is sideloaded, so it updates itself from the project's GitHub releases (ADR 0023). The repo is public, so no
token and no signed link are involved: the Trace API reads the latest release without a token and caches GitHub's
answer for 5 minutes, and the phone downloads the APK straight from the release.

```
phone ── GET /api/app/update ──────────────────────► Trace API ── GitHub releases API (anonymous, cached 5 min)
phone ◄─ { latest: { version, build, notes, size, sha256, url, publishedAt } | null }
phone ── GET <url> (no cookie, https, github.com) ──► GitHub (redirects to githubusercontent.com)
phone: verify SHA-256 when the release has one → PackageInstaller → Android asks "Update this app?"
```

API side (`apps/api/src/modules/app-update/`): `GET /api/app/update` is public. It answers `latest` only for a release that
has an asset named `trace-<version>-<versionCode>.apk` with a `https://github.com/` URL; a draft, a prerelease, a missing
APK or a GitHub failure all answer `latest: null`, so the app stays quiet. `sha256` is GitHub's digest of the asset, or
`null` when GitHub reports none.

## What the app does

| Step | Detail | Code |
| --- | --- | --- |
| Check | On launch and on resume, at most every 12 hours, and on demand from Profile > About > Check for updates. Only while connected. A failed automatic check is silent. | `core/update.dart` `AppUpdate.check` |
| Compare | The release's `build` (Android versionCode, the number after `+`) against this app's. Newer means an update. A `null` answer means none. | `buildOf`, `ReviewApi.latestRelease` (`GET /api/app/update`) |
| Offer | A Home banner and the update sheet: version, size, release notes. "Not now" hides the banner until a newer build exists. | `features/update/update_sheet.dart` |
| Permission | First time, Android must allow installs from this app ("Install unknown apps"). The sheet explains it and opens the right settings page, and carries on when the person returns. | `UpdatePhase.needsPermission` |
| Download | HTTPS, from the release's own `url` (host must be `github.com` or `githubusercontent.com`, checked on every redirect), with no cookie sent. Progress and Cancel. | `downloaderProvider`, `isAllowedDownloadUri`, `downloadChecked` |
| Verify | SHA-256 of the file against the release's `sha256` when there is one. A mismatch deletes the file and nothing is installed. With no digest the file is installed unverified; Android still refuses an APK signed with another key. | `AppUpdate.install` |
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
- No secret is involved: the releases are public and the download link is a plain `github.com` asset URL.
- The download goes only to `github.com` and `githubusercontent.com` over HTTPS on the default port, never to an IP address, and every redirect hop is checked before it is requested.

## Releasing so the app can find it

The Android workflow (`.github/workflows/android.yml`) attaches `trace-<version>-<versionCode>.apk` to each release.
The API parses exactly that name: a draft, a prerelease or a release without it is ignored, and the build number in the
name is what the app compares. GitHub reports each asset's SHA-256; the app uses it when present.

## Manual QA

| # | Scenario | Steps | Expected |
| --- | --- | --- | --- |
| U1 | No update | Profile > About > Check for updates on the newest build | "You're up to date" |
| U2 | Update appears | Publish a release with a higher build; open the app after 12 h or press Check | Home banner "Update available", Settings row flagged |
| U3 | Not now | Open the banner, press Not now | Banner gone; returns for a still newer build |
| U4 | First install | Fresh phone setting: press Download and install | Sheet explains the permission and opens the right settings page; after allowing and returning it offers the download again |
| U5 | Install | Download and install | Progress, then Android's "Update this app?"; after confirming, the app reopens on the new version with an "Updated to version x.y.z" toast that goes away by itself and does not return |
| U6 | Cleanup | After U5, check Settings > Apps > Storage / the cache | No leftover APK; captures, key and settings intact |
| U7 | Cancel | Cancel mid-download | Back to the offer; file removed |
| U8 | Offline | Press Check with no network | "Couldn't check" with a retry; nothing else breaks |
| U9 | Wrong key | Build a release signed with another key | Android refuses; the sheet explains that the key differs |
| U10 | No release | Point at an API whose GitHub answer is empty or failing (`latest: null`) | No banner, no errors |
| U11 | One Recents entry | Update in the app, tap Open in the installer, then open Recents | One Trace entry, no second task |
