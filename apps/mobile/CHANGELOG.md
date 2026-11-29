# Changelog

All notable changes to Expense Companion are listed here, newest first. The
format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

This file is hand-curated. Nothing generates it: add an entry in the same PR
as the change, under `Unreleased`, and move it under its version heading when
the release is cut. The `chore: release` commits only bump the version and are
not listed. Versions are `MAJOR.MINOR.PATCH+BUILD` (see `CLAUDE.md`,
Versioning); dates are the git tag dates.

## [Unreleased]

### Added
- Structured docs: `docs/README.md`, `docs/feature-map.md`, per-feature `CLAUDE.md` files, `docs/adr/`, `CONTRIBUTING.md`, issue and PR templates, and `scripts/check_feature_docs.sh` (issue #33).

## [1.0.0+18] - 2026-10-17

### Changed
- Review: Undo stays up longer (8 seconds) and a swipe must pass half the row width to commit (PR #32).

## [1.0.0+17] - 2026-10-17

### Security
- Disconnecting, or switching to a different server, deletes unsent captures (PR #30).
- An in-app update without a SHA-256 hash from the server is refused (PR #30).
- Release builds guard against debug signing (PR #30).

## [1.0.0+16] - 2026-10-16

### Changed
- Home draws each account as its real-world kind (credit or debit card, bank, cash, wallet, investment); Lucide icons (PR #28).

## [1.0.0+15] - 2026-10-16

No app change. Added `CLAUDE.md` with versioning, release and ticket rules (PR #26).

## [1.0.0+14] - 2026-10-16

### Added
- Live sync: Home, Activity, Review and accounts refresh from the server while the app is open (SSE with polling fallback) (PR #22).
- Back returns to Home, then asks before exiting (PR #19).

### Fixed
- Release workflow keeps the release when another PR merges during the build (PR #24).

## [1.0.0+13] - 2026-10-16

### Fixed
- Haptics play through the vibrator so they work on every phone (PR #21).

## [1.0.0+12] - 2026-10-16

### Added
- Optional app lock using fingerprint, face or the phone's screen lock (PR #15).

### Fixed
- Review swipe field keeps rounded corners; "Confirm all" sits on the first day's header; stronger tab haptic (PR #15).

## [1.0.0+11] - 2026-10-15

### Added
- In-app update: finds new releases, downloads, verifies SHA-256, installs, and cleans up (PR #17).

## [1.0.0+10] - 2026-10-15

### Added
- Activity filter sheet, filter chips, search history with highlight, per-day totals (PR #13).
- Appearance and privacy settings, swipe left to remove, original message peek, wide-screen layout (PR #13).
- Drag along the tab bar to switch tabs, bar hides while scrolling, month breakdown sheet, setup checklist (PR #13).
- Themed launcher icon; design system as a live style guide; Play security docs (PR #13).

### Changed
- Better capture accuracy; text and primary buttons meet AA contrast (PR #13).

### Fixed
- Confirmed rows no longer flash back after a swipe (PR #13).

## [1.0.0+9] - 2026-10-14

### Changed
- Apple-style refresh with splash screen and onboarding tour (PR #11).

## [1.0.0+8] - 2026-10-13

### Changed
- Dark-first redesign with a gold hero and accounts (PR #9).

## [1.0.0+7] - 2026-09-30

### Changed
- Home appears at once from a cached copy and loads with one request (PR #8).

## [1.0.0+6] - 2026-09-30

### Changed
- Polished Home, capture log, Connect, Settings, Activity, Review and transaction sheets; Undo snackbars time out (PR #6).

## [1.0.0+5] - 2026-09-30

### Added
- First release published by CI on merge to `main` (PR #2).
- Activity tab and iOS-style UI redesign (PR #4).

Earlier work (Android capture, upload and Review) came in the initial commit `6590106` and was not tagged.

[Unreleased]: https://github.com/TVRCloud/expense-tracker-mobile/compare/v1.0.0+18...HEAD
[1.0.0+18]: https://github.com/TVRCloud/expense-tracker-mobile/compare/v1.0.0+17...v1.0.0+18
[1.0.0+17]: https://github.com/TVRCloud/expense-tracker-mobile/compare/v1.0.0+16...v1.0.0+17
[1.0.0+16]: https://github.com/TVRCloud/expense-tracker-mobile/compare/v1.0.0+15...v1.0.0+16
[1.0.0+15]: https://github.com/TVRCloud/expense-tracker-mobile/compare/v1.0.0+14...v1.0.0+15
[1.0.0+14]: https://github.com/TVRCloud/expense-tracker-mobile/compare/v1.0.0+13...v1.0.0+14
[1.0.0+13]: https://github.com/TVRCloud/expense-tracker-mobile/compare/v1.0.0+12...v1.0.0+13
[1.0.0+12]: https://github.com/TVRCloud/expense-tracker-mobile/compare/v1.0.0+11...v1.0.0+12
[1.0.0+11]: https://github.com/TVRCloud/expense-tracker-mobile/compare/v1.0.0+10...v1.0.0+11
[1.0.0+10]: https://github.com/TVRCloud/expense-tracker-mobile/compare/v1.0.0+9...v1.0.0+10
[1.0.0+9]: https://github.com/TVRCloud/expense-tracker-mobile/compare/v1.0.0+8...v1.0.0+9
[1.0.0+8]: https://github.com/TVRCloud/expense-tracker-mobile/compare/v1.0.0+7...v1.0.0+8
[1.0.0+7]: https://github.com/TVRCloud/expense-tracker-mobile/compare/v1.0.0+6...v1.0.0+7
[1.0.0+6]: https://github.com/TVRCloud/expense-tracker-mobile/compare/v1.0.0+5...v1.0.0+6
[1.0.0+5]: https://github.com/TVRCloud/expense-tracker-mobile/releases/tag/v1.0.0+5
