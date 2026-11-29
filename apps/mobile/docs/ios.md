# iPhone and iPad

The app also runs on iPhone and iPad, for personal use: it is installed from Xcode with a free Apple ID, never
published to the App Store or TestFlight. Android stays the full app; see `docs/qa-matrix.md` rows 251 to 255 for what
to check on a real iPhone.

## What works and what does not

| | iPhone and iPad | Why |
|---|---|---|
| Home, Activity, Review, Plan, every money screen, Settings, Bank sync, rules, CSV import and export, backup | Yes | Plain Flutter and the server |
| Add a transaction by hand, scan the connect QR, attach a receipt, Munshi by voice, app lock (Face ID) | Yes | Plugins that support iOS |
| Automatic capture of bank SMS and bank-app notifications | No | iOS gives apps no access to messages or other apps' notifications |
| Home screen widgets, alerts as phone notifications | Not yet | Later tickets (WidgetKit, background refresh) |
| In-app update, "Keep capture running", Munshi window over the home screen, "lock when the screen turns off" | No | Android only |

The app asks `platformCapabilitiesProvider` (`lib/core/platform_capabilities.dart`) what the phone can do and hides
the rows that need something it cannot, so nothing on iOS offers a feature that cannot work.

## Where the key lives

`ios/Runner/CaptureHostApiImpl.swift` implements the credentials and Home cache part of `CaptureHostApi` with the
Keychain (`AfterFirstUnlockThisDeviceOnly`; the URL and key are one item, so a failed write cannot pair a new server with the old key) and an AES-GCM key kept there too. As on Android the API key never comes back
to Dart in full. The Keychain survives a delete and reinstall, so the first run of an install clears it. The capture
methods answer "nothing here". `ios/Runner/CaptureApi.g.swift` is generated: run
`dart run pigeon --input pigeons/capture_api.dart`, never edit it by hand.

## Install on your own iPhone (free Apple ID)

1. On the iPhone: Settings > Privacy & Security > Developer Mode > on, then restart when asked.
2. Plug the iPhone into the Mac, unlock it, tap Trust.
3. On the Mac: `open ios/Runner.xcworkspace` (the workspace, not the project).
4. In Xcode pick the Runner target > Signing & Capabilities > tick Automatically manage signing > Team: add your Apple
   ID under Xcode > Settings > Accounts if it is not listed, then choose "(Personal Team)". If Xcode says the bundle
   identifier is taken, change it to something of yours, for example `com.<yourname>.expenseCompanion`.
5. Pick your iPhone in the device list at the top, then press Run. Or from a terminal: `flutter run --release -d <device id>`
   (`flutter devices` lists it).
6. First launch: Settings > General > VPN & Device Management > your Apple ID > Trust. Open the app again.

A free Apple ID signs the app for 7 days. After that it stops opening until you press Run again from Xcode (the data
stays). A free account can register about 10 app IDs a week, and an app extension counts as one.
