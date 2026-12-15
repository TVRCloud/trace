# Release

Today the app is sideloaded: distribute the signed APK through a private
GitHub release or a direct file share. Publishing to Google Play is covered at
the end of this file and in `docs/play/`.

1. Releases are built by CI, not by hand: after a release that changed `apps/mobile`, or from Actions > Ship: Android APK > Run workflow (root ADR 0022 and 0026). The workflow sets the version from the release tag and the build number (versionCode) from its run number, builds `flutter build apk --release --target-platform android-arm64 --obfuscate`, signs it with the production key and attaches `trace-<version>-<runNumber>.apk` to the GitHub release. A new APK installs over the old one when it has the same id (`app.tracemoney.android`) and the same signing key. The signing key is a GitHub production-environment secret; the owner keeps a backup outside the repo.
2. Create a keystore once (keep it out of git):
   `keytool -genkey -v -keystore ~/keys/expense-companion.jks -keyalg RSA -keysize 4096 -validity 10000 -alias companion`
3. Add `android/key.properties` (gitignored) with `storePassword`, `keyPassword`,
   `keyAlias`, `storeFile`. `android/app/build.gradle.kts` picks it up
   automatically; without it the release build fails (set
   `ALLOW_DEBUG_SIGNED_RELEASE=1` for a throwaway debug-signed build that
   will not update over a real release). Switching keys once requires
   uninstalling the old build.
   The release is built with R8 (`isMinifyEnabled`, rules in
   `android/app/proguard-rules.pro`) and `--obfuscate --split-debug-info`, so a
   crash trace is unreadable without that build's symbols. The script copies
   them, plus R8's `mapping.txt`, next to the APK as
   symbols; CI keeps the same files for 90 days as
   the `symbols-<version>` workflow artifact. Read a trace with
   `flutter symbolize -i trace.txt -d <symbols dir>` (Dart) and
   `retrace mapping.txt trace.txt` (Kotlin). If a release crashes only in the
   release build, suspect a missing keep rule first.
4. `flutter build apk --release --obfuscate --split-debug-info=build/symbols` and check:
   - `aapt2 dump xmltree ... AndroidManifest.xml`: `usesCleartextTraffic=false`,
     receiver/listener `enabled=false`, no debug network config.
   - Connect rejects `http://`.
5. Run `docs/qa-matrix.md` rows 1, 4, 5, 8, 9, 13, 14 on a physical phone.
6. `gh release create vX.Y.Z build/app/outputs/flutter-apk/app-release.apk --notes ...`
   in the private repo (only when you decide to publish).

Upgrading keeps the Keystore keys and the outbox. Reinstalling after
uninstall loses both (by design: no backups).

## Publishing to Google Play

See `docs/play/` (privacy policy draft, Data safety answers, permissions
declaration) and `docs/security.md`. Read the declaration notes first: Play
restricts `RECEIVE_SMS` and approval is not guaranteed. A Play upload needs an
`.aab` built with the real key (`flutter build appbundle --release`), which now
fails without `android/key.properties`.

## Version name from the PR title

The Release workflow decides the version name when a PR merges. `scripts/release_bump.sh "<title>" "<labels>" <current name> <releases at this name>` prints the level and the next name, for example `build 1.8.0` for a `fix: ...` on 1.8.0, or `patch 1.8.1` once nine releases carry 1.8.0. The rules are in `CLAUDE.md` ("Versioning"): the build number after `+` rises on every release and never resets; the patch number rises after nine releases under one name; the minor number rises only with a `minor` label and the major number only with a `major` label (when the owner asks). `none` (docs, chore, ci, test, style, build titles, or the `no-release` label) builds nothing. The title and labels are passed to the script through the environment, never pasted into the shell, because a PR title is user input.

Installed apps find each release by itself (`docs/updates.md`): the backend reads this repo's latest release, so every merge to `main` that CI releases becomes an update. The tag must stay `vMAJOR.MINOR.PATCH+BUILD` and the release must carry one `.apk`. Sign with the same key every time or Android refuses the install.

### If two PRs merge close together
A release build takes about 12 minutes. If another PR lands on `main` meanwhile, the workflow rebases the version bump onto it (up to five tries), pushes `main`, and only then pushes the tag. The release still carries the APK that was built, so it does not include the PR that merged during the build; the next release does. To publish a build by hand: Actions > Release > Run workflow.

