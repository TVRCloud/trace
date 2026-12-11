# Trace (Android app)

The Trace Android app, in the Trace monorepo ([ADR 0026](../../docs/adr/0026-flutter-android-app.md)). It signs in to the
Trace API (`apps/api`) with email and password, and shows Overview, Transactions, Accounts, Budgets, credit cards and
the Review inbox from real endpoints. It also captures bank SMS and bank-app notifications on the phone, filters them
on-device, and uploads them to `POST /api/captures/sync` for review. Features whose backend is not built yet are
not in the app (see `docs/feature-map.md` and the root `docs/progress.md`).

- Application id: `app.tracemoney.android` (Kotlin package and `namespace` stay `com.trace.app`) · minSdk 26 · targetSdk 36 (Flutter 3.47)
- Capture + upload are native Kotlin (work with the Flutter UI dead); the UI talks to them through Pigeon
  (`pigeons/capture_api.dart`).
- API address: `--dart-define=API_URL=...` (default production). Local API from the emulator:
  `flutter run --dart-define=API_URL=http://10.0.2.2:8787` (debug builds only allow that cleartext host).
- No analytics. Crash reports go to Sentry (`lib/core/telemetry/`, release builds only, redacted, ADR 0019). Raw SMS text and the session cookie are never logged or sent.
- Message text stays on the phone (ADR 0025, 0027): the Review sheets show the message behind an item, and Settings > Unmatched messages keeps the ones no parser format matched (90 days, 200 at most) so a masked copy can be shared when the parser is improved.

## Build and test

```sh
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # freezed / json
dart run pigeon --input pigeons/capture_api.dart           # only after editing the Pigeon file
flutter analyze
flutter test
(cd android && ./gradlew testDebugUnitTest)                # Kotlin JVM tests
flutter build apk --debug
```

Gradle needs a JDK 17+. Android Studio's bundled one works:
`export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"`.

On-device checks (emulator running):

```sh
```

## Documentation

Start at [`docs/README.md`](docs/README.md): the docs index and reading order. [`docs/feature-map.md`](docs/feature-map.md) locates each feature's code.

| Doc | What it covers |
| --- | --- |
| `docs/architecture.md` | Data flow, capture and upload pipeline |
| `docs/design-system.md` | Tokens, components, rules and how to change them |
| `docs/security.md` | Security controls and the pre-upload checklist |
| `docs/play/privacy-policy.md` | Privacy policy draft (fill the placeholders, host it) |
| `docs/play/data-safety.md` | Answers for the Play Data safety form |
| `docs/play/permissions-declaration.md` | `RECEIVE_SMS` declaration text and fallbacks |
| `docs/release.md` | Building, signing, sideloading and Play publishing |
| `docs/updates.md` | In-app updates: how the app finds, verifies and installs a new version, and the cleanup |
| `docs/qa-matrix.md` | Manual device QA |

## Design system

Tokens, components and rules live in code and are documented in
`docs/design-system.md`. Three ways to see it:

- **In the app:** a debug build, Settings > About > Design system. It renders
  the real tokens and widgets, so editing `lib/theme/tokens.dart` or a shared
  widget changes the app and that screen together.
- **As a page:** the private review page
  [Expense Companion Design System](https://claude.ai/artifact/3uGXtmM3cFKg8jZpr9SAC6)
  (tokens per theme, brand book, component previews). It mirrors the code for
  review and comments; it is not the source of truth, and editing it does not
  change the app. Ask for the change in chat or a comment, and it is made in
  the code and the page republished. Only people it is shared with can open it.
- **In the docs:** `docs/design-system.md`.

## On-device capture filter

`capture/CaptureFilter.kt` decides what leaves the phone, before anything is
stored: OTPs are dropped (a "never share OTP" warning inside a real payment
alert does not count), senders must be known bank/payment headers or on your
allowlist (any other `XX-NAME` header only if you switch that on), notifications only from the apps you pick, and the text must show
money moving. Skips are counted by reason, never stored as text, and shown in
Activity > Captures. Covered by `CaptureFilterTest.kt`.

## Layout

```
android/app/src/main/kotlin/com/trace/app/
  MainActivity.kt                 Pigeon setup, permission result hook
  capture/CaptureFilter.kt        privacy gate (sender / bank app / money / OTP) + NotificationText
  capture/DeviceMatcher.kt        cheap amount/last4/direction parse, SMS-vs-notification match
  capture/Outbox.kt               Room entity + DAO + database (version 2: unmatched flag)
  capture/OutboxRepository.kt     outbox state machine (5-min notification hold, merge, kept text for Review and the unmatched log)
  capture/Upload.kt               UploadRunner (sequential), UploadWorker, scheduler, events
  capture/Reread.kt               re-read of kept Review messages after a parser update
  capture/UploadPolicy.kt         2xx / 401 / 429 / 4xx / 5xx decisions, backoff, Retry-After
  capture/Secure.kt               Keystore AES-GCM text cipher, encrypted creds, URL rules, skip counters
  capture/Receivers.kt            SmsReceiver, BankNotificationListener, BootReceiver
  capture/CaptureHostApiImpl.kt   Pigeon host API
  capture/CaptureApi.g.kt         generated
pigeons/capture_api.dart
lib/  main.dart app.dart router.dart theme/ core/{api,native} shared/
      features/{activity,connect,design_system,home,onboarding,review,settings,splash}
test/ integration_test/ scripts/ docs/
```

See `docs/architecture.md` for the data flow and `docs/qa-matrix.md` for manual QA.
