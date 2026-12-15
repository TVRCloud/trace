# Splash
Purpose: launch overlay that hands off from the native launch screen to the app.

## Files
- splash_overlay.dart: `SplashOverlay`; mark and ring turn, name fades up, overlay lifts away.

## Talks to
- Drawn by `lib/app.dart` when `TraceApp(showSplash: true)`; `main()` turns it on, tests leave it off. Uses `BrandMark` from `lib/shared/brand_mark.dart`. No providers, no network.

## Rules and gotchas
- It opens on exactly what the native launch screen shows so the hand-off has no jump.
- Under "remove animations" it is a short cross-fade.

## Tests
- None dedicated. Tests build the app with the splash off.

## Last changed
PR #11 (Apple-style refresh).

Type: the wordmark is `headlineSmall` with no custom size or tracking (a picture handed off from the native launch screen).
