# Lock
Purpose: full-screen cover shown while the optional app lock is active.

## Files
- lock_screen.dart: opaque, touch-absorbing screen that asks for the device screen lock on appear; Unlock button asks again.

## Talks to
- Providers: `appLockedProvider` and `appAuthProvider` in `lib/core/app_lock.dart`; settings in `lib/core/prefs.dart` (`appLockEnabledProvider`, `appLockDelayProvider`).
- Plugin: `local_auth` through the `AppAuth` seam. No web API.

## Rules and gotchas
- Mounted by `lib/app.dart`; the app underneath is hidden from screen readers while locked.
- Relock happens on resume after at least the chosen delay (0, 1 or 5 minutes); `inactive` is ignored so system dialogs do not lock.
- Turning the lock on first requires passing it; with no phone screen lock the app opens rather than locking the owner out (`docs/security.md`).
- Back while locked leaves the app at once (handled in `lib/shared/app_shell.dart`).

## Tests
- `test/app_lock_test.dart`.
- `docs/qa-matrix.md` rows 46 to 50.

## Last changed
HIG audit wave 2: Material icon to Lucide.
PR #15 (app lock).
