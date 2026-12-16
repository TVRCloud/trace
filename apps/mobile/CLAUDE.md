# Trace Android app: rules for Claude

The Trace Android app (Flutter UI, native Kotlin capture), part of the Trace monorepo ([ADR 0026](../../docs/adr/0026-flutter-android-app.md)). It talks to the Trace API in `apps/api` with Better Auth session cookies (`lib/core/auth/`). Sideloaded, never on Google Play (`REQUEST_INSTALL_PACKAGES` for in-app updates). Root `CLAUDE.md` rules apply too: work on `develop`, ship by PR, no attribution, free tiers only. Features with no Trace endpoint are removed, not faked.

## Before you call a change done
- `flutter analyze` must report **No issues found** (0, infos included) and `flutter test --exclude-tags goldens` must pass. The route smoke and route table tests (`test/route_smoke_test.dart`, `test/route_table_test.dart`) run in it: a new or renamed route updates both (a renamed path keeps a redirect). Plan wording is pinned to the web by `test/plan_text_golden_test.dart`.
- A change to how a screen looks or is reached also runs the local screen pictures: `flutter test --tags goldens` (52 PNGs in `test/goldens/screens/`, real fonts, fixed clock). Look at what changed, then redraw only the intended ones with `flutter test --tags goldens --update-goldens` and commit the PNGs. Never run `dart format` on folders or existing files (the repo is not in default format); `dart fix --apply --code=<lint>` one lint at a time and check `git diff --stat`. If Kotlin changed, also `(cd android && ./gradlew testDebugUnitTest)` (needs JDK 17+: `export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"`).
- Run `dart run pigeon --input pigeons/<file>.dart` after editing a Pigeon file; never edit `*.g.dart` / `*.g.kt` by hand.
- Add or update tests with the change, and a row in `docs/qa-matrix.md` for anything that needs a real phone.

## No admin in the app
Admin features exist only on the web (ADR 0021). Never add an admin badge, role row, admin-only screen or test row to the app; the app treats an admin like any other user. The admin switches (sign-in look, screenshots) are changed on the web and only read by the app through `GET /api/config`.

## Inherited code: audit while you work
The app started as the old Flutter app, so none of it is trusted just because it exists. Every time you touch a screen, a native class or a dependency, also check the neighbourhood and fix or record what you find. Checklist:
- **Transport:** HTTPS only; cleartext only to `10.0.2.2` in the debug build (`android/app/src/debug`). No `Authorization` or cookie value in logs, Sentry events (`lib/core/telemetry/redact.dart`) or crash text.
- **Secrets at rest:** the session cookie and Better Auth's `session_data` cache cookie live only in Keystore-encrypted native storage, never in Dart prefs or files. The pending saves list (native encrypted file) and sheet drafts (Keystore-encrypted prefs) hold amounts and names: never plain text, never logged, wiped on sign-out (`lib/core/offline/CLAUDE.md`). SMS text is never stored or sent beyond what `/api/captures/sync` asks for.
- **Permissions and exported components:** each one is justified and used; remove what a removed feature left behind (done: microphone, camera, Munshi, Alerts on this phone, the Spent widget; Left today has no widget or provider any more; its store is only wiped, Quick add and Recent use their own stores). Exported receivers need a permission or an intent filter that only the system can send.
- **Backups:** `allowBackup` off and the extraction rules exclude everything.
- **Server-driven controls are honoured:** `auth_look` and `screenshots_allowed` come from `GET /api/config` (`lib/core/auth/auth_look.dart`, `lib/core/screenshot_policy.dart`). A new admin control needs its app side in the same change.
- **Push (ADR 0038):** Firebase only through `com.google.firebase:firebase-messaging`, started by hand from the public values in `android/firebase.properties` (empty means push off, no crash); no google-services plugin, no Analytics (`firebase_analytics_collection_enabled` off, token creation off until the person turns push on). The token lives in EncryptedSharedPreferences, never in Dart prefs, logs or Sentry; never log a title or body. `TraceMessagingService` is not exported and drops messages when signed out or with no stored token.
- **No dead controls:** a switch or row whose backend does not exist is hidden, not left to do nothing (done: Alerts on this phone, removed with its code).
- **Dependencies:** when `pubspec.yaml` changes, run `flutter pub outdated` and look for security advisories; prefer patch bumps in the same change.
- **Updates:** the installer only takes the release URL on github.com, checks SHA-256, and needs the same signing key.
- **Same rules as the web and API:** ADR 0014 to 0016 (sessions, response format), ADR 0021 (no admin in the app), `docs/guidelines/states.md` (loading, empty, error, offline), 200% text, no mock data.
- **Record it:** a finding you cannot fix now goes into `docs/progress.md` open items; a lasting decision becomes an ADR.

## Docs and feature context
- Read `docs/feature-map.md` first to locate a feature, then that feature directory's `CLAUDE.md`, before opening code. `docs/README.md` indexes the rest.
- On every edit in a feature directory, update that directory's `CLAUDE.md` (Files list, gotchas) and its row in `docs/feature-map.md` in the same change.
- A new feature directory needs a `CLAUDE.md` (same sections as its neighbours) and a feature-map row.
- `bash scripts/check_feature_docs.sh` checks this against `origin/main`.

@docs/feature-map.md

## Design system
- **Any UI or design work starts by loading the `frontend-design` and `apple-design` skills**, aiming for Apple craft with a CRED-like finish and real micro-interactions. Stock Material look is not accepted. Follow "Money screens: the direction" in `docs/design-system.md`, build from `lib/shared/premium.dart`, and before calling it done render it (`FLUTTER_ROOT=$(dirname $(dirname $(which flutter))) flutter test tool/shots/audit_shots_test.dart --update-goldens` draws every route and sheet into `build/shots/audit/`; the other `tool/shots/*_test.dart` draw states, the dock and tablet layouts) and look at the PNGs in light and dark and at 200% text. Agents and forks doing UI get the same instruction.
- Colours, spacing, radii and sizes come from `lib/theme/tokens.dart` and the theme. No raw `Color(0x...)` anywhere else (a test fails the build). Rules and the component list are in `docs/design-system.md`.
- Text colours must keep 4.5:1 contrast in both themes (`test/contrast_test.dart`).
- Layouts must survive 200% text. Screens are tested at 1x and 2x.
- When tokens or shared components change, update `docs/design-system.md` and the design system artifact so the page matches the code.

## Versioning and releases
Version and build number come from the repo's release tag and the workflow run number (`.github/workflows/android.yml`, ADR 0022 and 0026): `trace-<version>-<runNumber>.apk` is attached to each GitHub release. Do not edit `pubspec.yaml` version or `lib/core/version.dart` by hand for a release. Sign every release with the same key. Work goes to `develop`; "ship" is a PR to `main` (root `docs/conventions.md`).

## Code review before every push
Before any `git push` (a feature, a fix, or a merge-conflict repair), review the diff first: run the `code-review` skill, or have a reviewer agent read it, fix what it finds, then push. Passing tests and the analyzer is not a review. A repair that resolves conflicts can introduce duplicated lines (a repeated enum value or `if` condition), so it is reviewed too.

Tickets and PRs: follow the root `CLAUDE.md` and `docs/conventions.md` (GitHub issues on TVRCloud/trace, conventional commits, no Claude attribution).
