# 0026. The Android app is Flutter, not Expo

- Status: Accepted
- Date: 2026-11-29
- Supersedes: the mobile parts of [0001](0001-stack-and-monorepo.md) and [0022](0022-android-release-builds.md)

## Context

The owner already had a mature Flutter app (`expense-tracker-mobile`): about 40 features, native Kotlin SMS and notification capture, widgets, alerts, an in-app updater and a finished design system. The Expo rebuild was re-doing that work screen by screen and had never compiled its native capture module. The owner chose to keep the Flutter app and point it at the Trace API.

## Decision

- `apps/mobile` is the Flutter app (Dart package `trace_money`). The Expo app and its config plugins were deleted. It is not a pnpm package; pnpm and Turborepo ignore it. Root `pnpm check` does not run Flutter: use `flutter analyze` and `flutter test` in `apps/mobile`.
- Android id was `com.trace.app`, the id the Expo APK already used, and the same signing key signs it. **Changed on 2026-12-01 to `app.tracemoney.android`**: Google's developer verification (limited distribution account) only registers ids never seen before on Android, and `com.trace.app` was taken. The new id installs as a separate app (no update over the old one); the Kotlin package and `namespace` stay `com.trace.app`. The next sentence describes the original plan. An installed Expo build therefore updates in place through the in-app updater. The user signs in again (the session lived in Expo's SecureStore).
- **Auth:** email and password against Better Auth. The API strips the session token from JSON bodies (ADR 0014), so the app reads the session cookie from `Set-Cookie`, keeps it in the app's encrypted native storage, and sends it as a `Cookie` header with `expo-origin: trace://` (the origin Better Auth's Expo plugin trusts) and `x-trace-client: android/<version>`. No API key, no server URL screen: the API address is a build setting (`--dart-define=API_URL`, default production).
- **Backend:** the Flutter clients use the real Trace endpoints (ADR 0016 format, no `{data}` wrapper). No mock data.
- **Features without a Trace backend** (loans, goals, bills, tax, investments, Munshi and the rest) are hidden, not faked. Each returns when its backend ships.
- **Releases:** `android.yml` builds with `flutter build apk --release --target-platform android-arm64 --obfuscate`, writes `android/key.properties` from the same production secrets, and attaches `trace-<version>-<runNumber>.apk` to the GitHub release, so `GET /api/app/update` and the in-app updater keep working unchanged. Dart symbols and the R8 mapping are kept 30 days as a workflow artifact.

## Consequences

- The most complete mobile code is reused; design and native capture are not rebuilt.
- Two languages in the repo. Mobile no longer shares TypeScript types with the API: request and response shapes are mirrored by hand in Dart, so a contract change needs a matching Dart change (Bruno requests stay the contract reference).
- Design tokens exist twice (`packages/ui-tokens` for web, `lib/theme/tokens.dart` for mobile). Keep them in step by hand.
- Error tracking for the Android app is `sentry_flutter` (`lib/core/telemetry/`): release builds only, events redacted (a Dart port of the shared `redact` rules; keep the two in step), only the user id attached, no tracing or screenshots, DSN of project `trace-android` overridable with `--dart-define=SENTRY_DSN`. CI uploads the Dart symbols with the pinned `sentry-cli` so obfuscated traces are readable. There are no admin options in the app at all: admin features live only on the web (ADR 0021), and the app shows no admin badge, role or admin-only row. The R8 `mapping.txt` is only kept as a workflow artifact, so native Kotlin crashes may show obfuscated frames.
- The Expo SQLite/offline-sync plans (ADR 0012) are replaced by whatever the Flutter app's own cache does; revisit when Phase 2 starts.
