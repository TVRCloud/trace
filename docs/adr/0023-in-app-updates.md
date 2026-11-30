# 0023. In-app updates for the sideloaded Android app

- Status: Accepted
- Date: 2026-11-28

## Context

The Android app is installed from GitHub releases, not the Play Store, so it must update itself. Every ship that touches the app makes a signed APK (ADR 0022). The original app had an in-app updater (`../expense-tracker-mobile/docs/updates.md`). It went through its backend because that repo was private; Trace's repo is public.

## Decision

- **API:** `GET /api/app/update` (public) reads the 20 newest GitHub releases without a token (not `/releases/latest`, because the newest release can be web-only and carry no APK) and caches GitHub's answer for 5 minutes. It returns the newest release that has an APK, and only when it has an asset named `trace-<version>-<versionCode>.apk` with a `https://github.com/` URL, plus GitHub's SHA-256 digest. Drafts, prereleases and anything else give `null`, and so does a GitHub failure, so the app stays quiet.
- **Check:** in our own Android builds only (not Expo Go, not development). It runs at launch and when the app returns to the foreground, at most every 12 hours, plus Profile → Check for updates. A failed automatic check is silent. Builds are compared by versionCode, never by version name.
- **Offer:** an "Update available" row on Overview and an update sheet with the version, size and what's new. "Not now" hides it until a newer build exists.
- **Permission:** the sheet explains that Android asks once to allow installs from Trace (`REQUEST_INSTALL_PACKAGES`) and links to that setting.
- **Download:** over HTTPS into the app's private cache, with progress and Cancel. The SHA-256 must match the release's, otherwise the file is deleted and nothing is installed.
- **Install:** Android's own installer (an `ACTION_VIEW` intent with a content URI). Android also refuses an APK signed with another key.
- **After updating:**
  - On the first launch of a new build, leftovers are deleted, the stale "Not now" and the check timer are cleared, and "Updated to version x" shows once as a toast.
  - App data is kept by Android.

## Consequences

- `REQUEST_INSTALL_PACKAGES` keeps this build off Google Play. A Play build would leave the updater out.
- The person installs the first APK with the updater by hand, once.
- Release assets must keep the `trace-<version>-<versionCode>.apk` name (`android.yml`).
