# Pigeons
Purpose: source of truth for the typed Dart-Kotlin bridge.

## Files
- capture_api.dart: `CaptureHostApi` (credentials, channels, status, outbox log, bank apps, allowlist, generic-sender switch, Home cache encrypt and decrypt, sync) and `CaptureEventsApi` (`onOutboxChanged`).
- update_api.dart: `UpdateHostApi` (install permission, update file, install, cleanup, install error).
- widget_api.dart: `WidgetHostApi` (`update`, `updateRecent`, `updateMonth`, `setFlags`, `clear`, `takeLaunchAction`, `spentTier`) and the `WidgetData`, `WidgetRecentData` (with `WidgetRecentRow`) and `WidgetMonthData` (the Spent widget: `spentTodayMinor`, `spentMonthMinor`, `dayKey`, `monthKey`, `leftTodayMinor`, `dailyLimitMinor`, `alertAtPercent`, `rows` of `WidgetMonthRow`, `rowsComplete`, `week`) messages (amounts in minor units plus the currency code and its exponent, the privacy flag) for the home screen widgets.
- alerts_api.dart: `AlertsHostApi` (`isEnabled`, async `setEnabled`, `takeLaunchAction`) for phone notifications of alerts.

## Talks to
- Generates `lib/core/native/capture_api.g.dart`, `lib/core/native/update_api.g.dart`, `lib/core/native/widget_api.g.dart`, `lib/core/native/alerts_api.g.dart`, and `CaptureApi.g.kt` / `UpdateApi.g.kt` / `WidgetApi.g.kt` / `AlertsApi.g.kt` under `android/app/src/main/kotlin/app/trace/money/{capture,update,widget,alerts}/`.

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
Ticket 166 (Spent widget grows: `WidgetMonthRow`, more `WidgetMonthData` fields, `spentTier`); Ticket 146 (alerts API); Ticket 148 (Recent activity and This month messages); Ticket 152 (`WidgetMonthData` is now Spent: today and month, no budget totals); PR #138 (widget API added, ticket 67); PR #72 (cache cipher and generic-sender methods); PR #17 (update API added).
