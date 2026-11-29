# Scripts
Purpose: release build, on-device checks, and a mock backend.

## Files
- build_release.sh: bumps the build number in `pubspec.yaml`, rewrites `lib/core/version.dart`, builds the release APK with `--obfuscate --split-debug-info`, and keeps the Dart symbols and the R8 `mapping.txt` beside the APK (not a release asset; the workflow stores them as an artifact). Without them a release crash trace cannot be read.
- release_bump.sh: turns a PR title and labels into a bump level and the next version name (`minor 1.4.0`, or `build 1.4.0` for the `build-only` label: same name, build number +1); used by the Release workflow. Tested by `test/release_bump_test.dart`.
- e2e_native.sh: native pipeline on an emulator against `mock_backend.py` (no real key).
- e2e_emulator.sh: full flow on an emulator against the real backend (`E2E_KEY` required).
- mock_backend.py: stand-in for `POST /api/integrations/captures`; key `etk_000..` gives 401, `etk_111..` gives 201.
- check_feature_docs.sh: fails when a dir with a CLAUDE.md changed without that CLAUDE.md, or a `lib/features/*` dir lacks one.

## Talks to
- `build_release.sh` and `release_bump.sh` are run by `.github/workflows/release.yml`. E2E scripts use `adb` and `flutter`; `e2e_emulator.sh` needs the web backend on :3000.

## Rules and gotchas
- Every build needs a higher build number (the number after `+`) so it installs as an update; sign with the same key (`docs/release.md`).
- Do not change tag or asset naming; the backend and in-app update read it (`docs/updates.md`).
- `check_feature_docs.sh [base-ref]` defaults to `origin/main`.

## Tests
- `test/release_bump_test.dart` runs `release_bump.sh`. The other scripts are exercised by hand. Device checks listed in `docs/qa-matrix.md` (Automated table).

## Last changed
PR #72 (obfuscated release, symbols kept); PR #2 (release workflow).
