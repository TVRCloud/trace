# 0004. Sideload-only distribution with in-app update

Status: Accepted
Source: `docs/updates.md`, `docs/release.md`, `docs/security.md` ("In-app updates"), root `CLAUDE.md`; commit `15bdc2a` (PR #17).

## Context
The app is distributed as a signed APK from a private GitHub repo. A GitHub
token must never live inside an APK, yet phones should find new releases.

## Decision
The app is sideloaded and never published to Google Play. It declares
`REQUEST_INSTALL_PACKAGES` and updates itself: the phone asks the Expense
Tracker backend, which reads the releases with a server-side read-only token and
returns a short-lived signed download link. The app downloads over HTTPS with no
credentials, checks SHA-256 (an update without a hash is refused), and hands the
file to PackageInstaller. Releases are tagged `vMAJOR.MINOR.PATCH+BUILD` with
exactly one `.apk`, signed with one key every time.

## Consequences
- `REQUEST_INSTALL_PACKAGES` is why this build must not go to Google Play. The `docs/play/` material is for a possible separate build.
- Tag and asset naming are a contract with the backend (`src/lib/app-update.ts` in the web repo); do not change them.
- Changing the signing key breaks installs over the old build.
- Without the server token the app simply never sees an update.
- The installer only accepts files in the private update folder.
