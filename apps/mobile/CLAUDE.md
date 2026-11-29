# Trace Android app: rules for Claude

The Trace Android app (Flutter UI, native Kotlin capture), part of the Trace monorepo ([ADR 0026](../../docs/adr/0026-flutter-android-app.md)). It talks to the Trace API in `apps/api` with Better Auth session cookies (`lib/core/auth/`). Sideloaded, never on Google Play (`REQUEST_INSTALL_PACKAGES` for in-app updates). Root `CLAUDE.md` rules apply too: work on `develop`, ship by PR, no attribution, free tiers only. Features with no Trace endpoint are removed, not faked.

## Before you call a change done
- `flutter analyze` and `flutter test` must pass. If Kotlin changed, also `(cd android && ./gradlew testDebugUnitTest)` (needs JDK 17+: `export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"`).
- Run `dart run pigeon --input pigeons/<file>.dart` after editing a Pigeon file; never edit `*.g.dart` / `*.g.kt` by hand.
- Add or update tests with the change, and a row in `docs/qa-matrix.md` for anything that needs a real phone.

## No admin in the app
Admin features exist only on the web (ADR 0021). Never add an admin badge, role row, admin-only screen or test row to the app; the app treats an admin like any other user. The admin switches (sign-in look, screenshots) are changed on the web and only read by the app through `GET /api/config`.

## Docs and feature context
- Read `docs/feature-map.md` first to locate a feature, then that feature directory's `CLAUDE.md`, before opening code. `docs/README.md` indexes the rest.
- On every edit in a feature directory, update that directory's `CLAUDE.md` (Files list, gotchas) and its row in `docs/feature-map.md` in the same change.
- A new feature directory needs a `CLAUDE.md` (same sections as its neighbours) and a feature-map row.
- `bash scripts/check_feature_docs.sh` checks this against `origin/main`.

@docs/feature-map.md

## Design system
- **Any UI or design work starts by loading the `frontend-design` and `apple-design` skills**, aiming for Apple craft with a CRED-like finish and real micro-interactions. Stock Material look is not accepted. Follow "Money screens: the direction" in `docs/design-system.md`, build from `lib/shared/premium.dart`, and before calling it done render it (`FLUTTER_ROOT=$(dirname $(dirname $(which flutter))) flutter test tool/shots/shots_test.dart --update-goldens`) and look at the PNGs in light and dark and at 200% text. Agents and forks doing UI get the same instruction.
- Colours, spacing, radii and sizes come from `lib/theme/tokens.dart` and the theme. No raw `Color(0x...)` anywhere else (a test fails the build). Rules and the component list are in `docs/design-system.md`.
- Text colours must keep 4.5:1 contrast in both themes (`test/contrast_test.dart`).
- Layouts must survive 200% text. Screens are tested at 1x and 2x.
- When tokens or shared components change, update `docs/design-system.md` and the design system artifact so the page matches the code.

## Versioning and releases
Version and build number come from the repo's release tag and the workflow run number (`.github/workflows/android.yml`, ADR 0022 and 0026): `trace-<version>-<runNumber>.apk` is attached to each GitHub release. Do not edit `pubspec.yaml` version or `lib/core/version.dart` by hand for a release. Sign every release with the same key. Work goes to `develop`; "ship" is a PR to `main` (root `docs/conventions.md`).

## Code review before every push
Before any `git push` (a feature, a fix, or a merge-conflict repair), review the diff first: run the `code-review` skill, or have a reviewer agent read it, fix what it finds, then push. Passing tests and the analyzer is not a review. A repair that resolves conflicts can introduce duplicated lines (a repeated enum value or `if` condition), so it is reviewed too.

Tickets and PRs: follow the root `CLAUDE.md` and `docs/conventions.md` (GitHub issues on TVRCloud/trace, conventional commits, no Claude attribution).
