# 0022. Android release builds in GitHub Actions

- Status: Accepted (build steps superseded by [0026](0026-flutter-android-app.md): Flutter instead of Expo; triggers, signing and release assets are unchanged)
- Date: 2026-11-28

## Context

Every ship should produce an installable Android app, not only the web and API. Constraints: free tiers only, and a signing key that must never leak and never be lost (Android only accepts updates signed with the same key).

Options:
- **EAS Build (Expo's cloud).** The free tier has a small monthly quota (about 15 Android builds) in a low-priority queue. Expo would hold the key.
- **GitHub Actions.** Free for this public repository, with no quota. We hold the key. The build is `expo prebuild`, then Gradle.

## Decision

- **Pipelines** (owner's request):
  - Before merging, CI runs on the PR.
  - After merging to `main`: CI, then Deploy (API and web); Release (tag and GitHub release); and, after Release, Android build. CodeQL also scans.
  - Pushes to `develop` run nothing: the same checks run locally before each commit, and the ship PR runs them again.
- **Android build** (`.github/workflows/android.yml`):
  1. It runs after Release succeeds on `main`, and only when that commit got a version tag. A ship with no feat or fix commits makes no release and no build.
  2. The app version name is the tag (e.g. `0.6.2`). The version code is the workflow's run number, which only goes up.
  3. It runs `expo prebuild`, then `./gradlew assembleRelease`, signed with the upload key.
     - It builds for 64-bit ARM only (`-PreactNativeArchitectures=arm64-v8a`). That covers every phone of the last ~8 years, roughly halves the build time and shrinks the APK; 32-bit-only phones aren't supported.
     - It caches Gradle between runs (`gradle/actions/setup-gradle`, written only from `main`). Together these took the build from about 22 minutes to an expected 8 to 10.
  4. JavaScript source maps go to Sentry `trace-android` (release `android@<version>`, dist `<version code>`). The app sends the same release and dist, so Android stack traces are readable.
  5. `trace-<version>-<versionCode>.apk` is attached to the GitHub release (the in-app updater reads that name, ADR 0023).
  - **Only when needed:** after a release, the build runs only if `apps/mobile`, `packages/shared`, `packages/ui-tokens` or `packages/api-client` changed since the previous release. Web- or API-only releases build nothing.
  - **By hand:** Actions → Android build → Run workflow builds the latest release, or a given tag. The tag must be a published release whose commit is on `main`, so the signing key only ever builds reviewed code. This works only for tags made after this workflow and the signing plugin existed.
- **Signing:**
  - A PKCS12 upload key (`plugins/with-release-signing.js` adds the release signing config only when `ANDROID_KEYSTORE_FILE` is set; local prebuilds are unchanged).
  - The key and its passwords are secrets of the GitHub `production` environment only.
  - The owner keeps an offline backup. Losing the key means users can't update.
- **Later:** an AAB for the Play Store (same key as the upload key), and iOS if it's ever needed.

## Consequences

- Each ship with a release takes about 15 to 25 extra minutes of CI and costs nothing.
- The APK is for sideloading until the Play Store listing exists.
