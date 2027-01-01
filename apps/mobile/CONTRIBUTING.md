# Contributing to the Android app

Start with the root [CONTRIBUTING.md](../../CONTRIBUTING.md): setup, branches, commits and pull requests are the same
for the whole repo. This page adds what is specific to the app.

The rules live in [`CLAUDE.md`](CLAUDE.md); this page is the short path through
them. If the two disagree, `CLAUDE.md` wins. Find the code you need with
[`docs/feature-map.md`](docs/feature-map.md) and the docs index in
[`docs/README.md`](docs/README.md).

## Setup

- Flutter 3.47 (the version CI uses, see `.github/workflows/ci.yml`) and an Android device or emulator.
- JDK 17 or newer for Gradle. Android Studio's bundled JDK works:
  `export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"`.
- `flutter pub get`, then `dart run build_runner build --delete-conflicting-outputs` for freezed and JSON files.
- More commands and on-device checks: [`README.md`](README.md).

## Commands

```sh
flutter analyze
flutter test --exclude-tags goldens
(cd android && ./gradlew testDebugUnitTest)          # only if Kotlin changed
dart run pigeon --input pigeons/<file>.dart          # after editing a Pigeon file
bash scripts/check_feature_docs.sh origin/develop    # feature docs touched with the code
```

Never edit `*.g.dart`, `*.g.kt` or `*.freezed.dart` by hand.

## Branch, commit and PR

- Follow the root [CONTRIBUTING.md](../../CONTRIBUTING.md#open-a-pull-request): branch from `develop`, pull request into `develop`.
- The version and build number come from the release tag and the workflow run ([docs/release.md](docs/release.md)). Don't edit them by hand.
- Redact first: no passwords, API keys, OTPs, full account or card numbers, or real balances in tickets, PRs, screenshots or logs.

## Definition of done

- `flutter analyze` and `flutter test --exclude-tags goldens` pass; Kotlin tests pass if Kotlin changed.
- Tests added or updated, and a `docs/qa-matrix.md` row for anything that needs a real phone.
- UI follows `docs/design-system.md`: tokens only, 4.5:1 text contrast, layouts survive 200% text.
- Feature docs updated (below). Release notes come from the commit messages.

## Keeping feature docs current

Each feature directory has a `CLAUDE.md` (what the files are for, who they talk to, gotchas, tests). In the same PR as a code change in that directory:

1. Update the directory's `CLAUDE.md`: Files list, Talks to, gotchas, Tests.
2. Update the row in `docs/feature-map.md` if files, purpose, tests or web area changed.
3. A new feature directory needs its own `CLAUDE.md` (copy the shape of a neighbour) and a row in the map.
4. Run `bash scripts/check_feature_docs.sh [base-ref]`. It fails when a directory with a `CLAUDE.md` changed without it, or a `lib/features/*` directory has none.
5. Record a lasting design decision as an ADR in `docs/adr/`.

## Updating dependencies
Do it in small groups (direct packages, then dev tools, then the Android and iOS toolchains), and run the checks after each.
- Read each package's changelog first; take versions from `flutter pub outdated`, the Gradle and Google Maven metadata and the official release notes, not from memory.
- `flutter pub upgrade`, then raise the matching constraint in `pubspec.yaml`. Say in the PR why any package stays behind.
- Regenerate: `dart run pigeon --input pigeons/<file>.dart` for each Pigeon file and `dart run build_runner build --delete-conflicting-outputs`. Commit the generated files.
- Android: Android Gradle Plugin and Kotlin in `android/settings.gradle.kts`, the Gradle wrapper in `android/gradle/wrapper/gradle-wrapper.properties`, WorkManager and Room in `android/app/build.gradle.kts`. Run `(cd android && ./gradlew testDebugUnitTest)` and `flutter build apk --debug`.
- iOS: `cd ios && pod install`, then `flutter build ios --simulator --debug --no-codesign`. Xcode's "Update to recommended settings" for Runner is `LastUpgradeCheck` in `project.pbxproj` and `LastUpgradeVersion` in the Runner scheme; leave the Pods warning (CocoaPods regenerates it).
- Done when `flutter analyze`, `flutter test` and the Kotlin tests pass; render `tool/shots` again if a UI package changed.
