# Connect
Purpose: first-run and "Replace key" screens that verify a server URL and API key, then hand them to native storage.

## Files
- connect_screen.dart: URL and key form, verify step, connected state; `replacing` flag for Replace key. Right after the key is stored (before any other await) it renews the cached key header and the client and restarts the live connection (`RealtimeService.restart()`, so the old stream stops delivering the old account's events), then clears the Home copy, runs `resetAccountData` (every provider holding the old account's data, search history included) and removes the shared files after showing Connected. Any failure in those steps (not only an API or keystore error) returns the screen to the form with a plain message instead of leaving it on the spinner. It uses the `ProviderContainer` taken when Connect was pressed, so the clean-up does not depend on this screen still being there.
- scan_screen.dart: QR scanner for the key shown in web Settings > API keys (camera asked only when Scan is tapped).

## Talks to
- Providers: `keyVerifierProvider` (test seam), `captureNativeProvider`, `sessionProvider`, `outboxTickProvider`, `homeCacheProvider`.
- Native: `setCredentials` on `CaptureHostApi` (`pigeons/capture_api.dart`).
- Web API: `GET /api/integrations/summary` (key check).
- Parsing: `lib/core/qr.dart` (`parseConnectPayload`, `validateServerUrl`).

## Rules and gotchas
- The key is verified, handed to Kotlin, and dropped from Dart memory. Never log or store it in Dart.
- https only; debug builds also accept the emulator host (`validateServerUrl(allowEmulatorCleartext: kDebugMode)`).
- Router: `/connect?replace=1` stays reachable while connected; plain `/connect` redirects to `/home` once connected (`lib/router.dart`).
- Replacing the key with a different server drops the unsent queue; same server keeps it (qa rows 56, 57; logic in Kotlin, see `capture/CLAUDE.md`). Before that, with captures waiting, `resolveUnsent` offers Send now or Discard; Cancel keeps the old key.
- See `docs/security.md` for transport rules.

## Tests
- `test/screens_test.dart`, `test/qr_test.dart`, `test/hardening_ui_test.dart` (unsent prompt on Replace key).
- Real phone: `docs/qa-matrix.md` rows 19, 26, 56, 57, 63.

## Last changed
Ticket 194 (Cancel on a key replacement with nothing to go back to lands on Overview, `/home`: Profile, the old Settings, is now pushed over the tabs);
PR for the Disconnect clean-up (a new key also runs `resetAccountData` and `wipePrivateFiles`, so nothing of the old account is shown to the new one); PR for ticket 61 (replacing the key also drops the cached key header in `authSourceProvider`, not only the client); PR #73 (unsent prompt on Replace key); PR #11 (Apple-style refresh).
