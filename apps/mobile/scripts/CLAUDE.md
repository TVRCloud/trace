# Scripts
Purpose: a docs check. Release builds run in CI (`.github/workflows/android.yml`, ADR 0026), not from here.

## Files
- check_feature_docs.sh: fails when a dir with a CLAUDE.md changed without that CLAUDE.md, or a `lib/features/*` dir lacks one. `check_feature_docs.sh [base-ref]` defaults to `origin/develop`'s merge base if `origin/main` is not the right base. Paths are compared relative to `apps/mobile` (`git diff --relative`), the same as `git ls-files --others` gives them; before that fix the committed diff (repo-root paths) was never matched to a `CLAUDE.md`.

## Rules and gotchas
- The old build, release-bump, mock-backend and emulator scripts targeted the previous backend and repo and were removed. A local obfuscated release build is `flutter build apk --release --obfuscate --split-debug-info=build/symbols` with `android/key.properties` (docs/release.md).
- Do not change tag or asset naming; the API's `GET /api/app/update` and the in-app update read it (`docs/updates.md`).
