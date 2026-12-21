# Pigeons
Purpose: source of truth for the typed Dart-Kotlin bridge.

## Files
- capture_api.dart: `CaptureHostApi` (credentials, channels, status, outbox log, bank apps, allowlist, generic-sender switch, Home cache encrypt and decrypt, sync) and `CaptureEventsApi` (`onOutboxChanged`).
- update_api.dart: `UpdateHostApi` (install permission, update file, install, cleanup, install error).
- widget_api.dart: `WidgetHostApi` (`updateToday`, `updateRecent`, `canPinToday`, `requestPinToday`, `setFlags`, `clear`, `takeLaunchAction`) and the `WidgetTodayData` and `WidgetRecentData` (with `WidgetRecentRow`) messages (amounts in minor units plus the currency code and its exponent, the privacy flag) for the home screen widgets.

- push_api.dart: `PushHostApi` (`isAvailable`, `permissionState`, `deviceLabel`, `requestPermission`, `getToken`, `deleteToken`, `setUser`, `openSystemSettings`, `takeOpened`), `PushEventsApi` (`onOpened`), `PushPermission`, `PushOpened`.

## Talks to
- Generates `lib/core/native/capture_api.g.dart`, `lib/core/native/update_api.g.dart`, `lib/core/native/widget_api.g.dart`, and `CaptureApi.g.kt` / `UpdateApi.g.kt` / `WidgetApi.g.kt` under `android/app/src/main/kotlin/com/trace/app/{capture,update,widget}/`; `push_api.dart` makes `lib/core/native/push_api.g.dart` and `push/PushApi.g.kt`.

## Rules and gotchas
- `capture_api.dart` also writes `ios/Runner/CaptureApi.g.swift` (`swiftOut`); the iOS host is `ios/Runner/CaptureHostApiImpl.swift`. The other three Pigeon files have no Swift output yet.
- After editing a file here run `dart run pigeon --input pigeons/<file>.dart` and commit the generated files. Never edit `*.g.dart` / `*.g.kt` by hand.
- The API key goes in through `setCredentials` and never comes back in full. `OutboxEntry` never carries raw text.
- Then update `lib/core/native/capture_native.dart` and the Kotlin impl (`lib/core/native/CLAUDE.md`).
- Update API stays separate so capture never depends on updates; the widget API is separate for the same reason.

## Tests
- `test/helpers/fake_native.dart`, `integration_test/native_bridge_test.dart`.

## Last changed
Ticket 173 (Swift output for the capture API);
Issue #44 (`WidgetData`/`update` replaced by `WidgetTodayData`/`updateToday`, pin methods); Wave 2.2 (the Spent and alerts messages and APIs removed); Ticket 148 (Recent activity message); PR #138 (widget API added, ticket 67); PR #72 (cache cipher and generic-sender methods); PR #17 (update API added).
