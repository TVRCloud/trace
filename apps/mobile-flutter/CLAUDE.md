# Expense Companion (Android): rules for Claude

Sideloaded Android app (Flutter UI, native Kotlin capture). See `README.md` and `docs/`. It is never published to Google Play (`REQUEST_INSTALL_PACKAGES` for in-app updates).

## Before you call a change done
- `flutter analyze` and `flutter test` must pass. If Kotlin changed, also `(cd android && ./gradlew testDebugUnitTest)` (needs JDK 17+: `export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"`).
- Run `dart run pigeon --input pigeons/<file>.dart` after editing a Pigeon file; never edit `*.g.dart` / `*.g.kt` by hand.
- Add or update tests with the change, and a row in `docs/qa-matrix.md` for anything that needs a real phone.

## Docs and feature context
- Read `docs/feature-map.md` first to locate a feature, then that feature directory's `CLAUDE.md`, before opening code. `docs/README.md` indexes the rest.
- On every edit in a feature directory, update that directory's `CLAUDE.md` (Files list, gotchas) and its row in `docs/feature-map.md` in the same change.
- A new feature directory needs a `CLAUDE.md` (same sections as its neighbours) and a feature-map row.
- `bash scripts/check_feature_docs.sh` checks this against `origin/main`.

@docs/feature-map.md

## Design system
- **Any UI or design work starts by loading the `frontend-design` and `apple-design` skills**, aiming for Apple craft with a CRED-like finish and real micro-interactions. Stock Material look is not accepted. Follow "Money screens: the direction" in `docs/design-system.md`, build from `lib/shared/premium.dart`, and before calling it done render it (`FLUTTER_ROOT=$(dirname $(dirname $(which flutter))) flutter test tool/shots/shots_test.dart --update-goldens`) and look at the PNGs in light and dark and at 200% text. Agents and forks doing UI get the same instruction.
- Colours, spacing, radii and sizes come from `lib/theme/tokens.dart` and the theme. No raw `Color(0x...)` anywhere else (a test fails the build). Rules and the component list are in `docs/design-system.md`.
- Text colours must keep 4.5:1 contrast in both themes (`test/contrast_test.dart`).
- Layouts must survive 200% text. Screens are tested at 1x and 2x.
- When tokens or shared components change, update `docs/design-system.md` and the design system artifact so the page matches the code.

## Versioning: slow, readable version numbers
Version is `MAJOR.MINOR.PATCH+BUILD` (for example `v1.8.0+57`). The owner's rule:
- **BUILD (`+x`)** goes up by one on every release and never resets. Android and the in-app update compare only it, so it must always rise.
- **PATCH** goes up after nine releases under one version name: `1.8.0` gets nine builds (`+56` to `+64`), then the next release is `1.8.1+65`. This is automatic.
- **MINOR** changes only for a big update: put the `minor` label on the PR. Never because the title says `feat:`.
- **MAJOR** changes only when the owner asks for it, with the `major` label. Never add it on your own; a `!` in a title does nothing.
- **No release:** a `docs:`, `chore:`, `ci:`, `test:`, `style:` or `build:` title, or the `no-release` label.
- A `patch` label forces a patch bump now; `build-only` forces a plain build. Label order when several are set: `no-release`, `major`, `minor`, `patch`, `build-only`.
- The PR title prefix still follows conventional commits, but it does not pick the level, except that the no-release prefixes skip the release. Never put a version number in a title, commit or branch name.
- How it runs: on merge, the Release workflow reads the PR title and labels and counts the releases already tagged with the current version name (`git ls-remote --tags`), then `scripts/release_bump.sh` prints the level and the next name. The build number goes up by one in `scripts/build_release.sh`. A manual run (Actions > Release > Run workflow) takes a typed version name such as `1.9.0`; empty keeps the name and raises only the build number.

## Phases: one branch, one release
Work that comes as a phase (a tracker ticket with sub-tickets) ships as one release.
- The phase has one integration branch, `phase-<n>-<slug>` (for example `phase-5-sync`), made from `main` by the first sub-ticket.
- Sub-ticket PRs target the phase branch, not `main`. The Release workflow only runs for PRs merged into `main`, so these merges release nothing. Keep the phase branch current by merging `main` into it when `main` moves.
- Each sub-ticket still gets its own branch `<issue-number>-<slug>`, its own PR, tests, docs and QA row, and is checked on the rendered screens.
- When every sub-ticket is in and `flutter analyze` and `flutter test` pass on the phase branch, open one PR from the phase branch to `main`. It lists the sub-tickets, has `Closes #<tracker>`, and its labels decide the version (add `minor` only if the phase is a big update; otherwise it is just a build). One merge, one release.
- The server (web repo) goes first: its phase branch merges to `main` and deploys before this repo's phase PR merges.
- **Every sub-ticket PR is independently reviewed before it merges into the phase branch.** The review is a code review of its diff by someone who did not write it (a reviewer agent or a person), not the builder's own read and not just passing tests and `flutter analyze`. Findings go back to the builder to fix with tests, and the PR is reviewed again until it reports no blocking findings; only then does it merge into the phase branch. This is what keeps the phase branch clean.
- The final PR from the phase branch to `main` then gets a light last pass over the combined diff: shared files where several sub-PRs edited the same lines (the Plan list, `router.dart`, the realtime refresh), merge-conflict repairs, and the rollout notes. Expect few findings; a long list means a sub-PR skipped its review.
- Bug fixes and one-off changes that are not part of a phase still go straight to `main` with their own title prefix.

## Code review before every push
Before any `git push` (a feature, a fix, or a merge-conflict repair), review the diff first: run the `code-review` skill, or have a reviewer agent read it, fix what it finds, then push. Passing tests and the analyzer is not a review. A repair that resolves conflicts can introduce duplicated lines (a repeated enum value or `if` condition), so it is reviewed too.

## Releases
- Every merge to `main` builds and publishes a release (about 12 minutes). Do not merge another PR until the Release run is green in the Actions tab. If one merged mid-build, the bump is rebased onto it and the release still publishes, but that APK lacks the later PR.
- Releases are tagged `vMAJOR.MINOR.PATCH+BUILD` with one `.apk`; the backend and the in-app update read exactly that shape (`docs/updates.md`). Do not change the tag or asset naming.
- Sign every release with the same key (`docs/release.md`).

## GitHub tickets and PRs
Keep every ticket short and easy to read. This matches the web repo's forms.

- **Only the title and the main section are required.** Leave out any section with nothing real in it. Do not pad.
- Issue sections, as `##` headings (the `gh` CLI cannot fill issue forms, so write the body by hand):
  - Bug: `## What is wrong?` (required), optional `## How can we see it?`, `## Where?`, `## Screenshots, errors, device`. Label `bug`.
  - Feature: `## What do you need?` (required), optional `## What would you like to happen?`, `## Where?`, `## Scope, mockups, links`. Label `enhancement`.
  - Task or chore: `## What and why?` (required), optional `## Steps`, `## Risks`.
- A sentence or two per section, bullets for lists. Titles are plain and specific, in sentence case, with no prefix (the prefix rule above is for PR titles only).
- PRs: `Closes #<issue>`, `## What changed and why`, `## How I checked it`, and only the `## Screenshots` and `## Rollout` parts that apply. Branch `<issue-number>-<short-slug>`, conventional commits.
- Redact first: never put passwords, API keys, OTPs, full account or card numbers, or real balances in a ticket, PR, screenshot or log.
- The global rule applies: no Claude attribution in commits, issues or PRs.
