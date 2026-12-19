# Design system screen
Purpose: debug-only living style guide that renders the real tokens and shared widgets.

## Files
- design_system_screen.dart: swatches, type scale (every theme role with size and weight, and every `MoneySize`), spacing, radii and component demos (the hero card, profile avatars and the New entry button at the top) with a light/dark switch.

## Talks to
- Reads `lib/theme/tokens.dart`, `lib/theme/app_theme.dart` and `lib/shared/*`. No providers, no network.
- Route `/design-system`, registered only when `kDebugMode` (`lib/router.dart`); opened from Settings > About in debug builds.

## Rules and gotchas
- The states section shows `ErrorState` by cause (offline, server with a reference), `InlineError`, `StaleNotice` and a `SkeletonRegion` built from the primitives.
- Adding a shared component means adding a demo here and a line in `docs/design-system.md`.
- Keep the review artifact in sync when tokens or components change (root `CLAUDE.md`, Design system).
- Never add raw `Color(0x...)` here; the test fails the build.

## Tests
- `test/design_system_test.dart` (no raw colour literals outside `tokens.dart`; renders at 1x and 2x text in both themes).

## Last changed
The segment controls on this screen (`SegmentedPills`) now glide through `shared/glide_pill.dart`; no code change here;
Design audit group 2: the demo shows the neutral `RowIcon`, `RowIcon.tinted`, the solid hero card and the ink section link;
Design audit C1: the colour list shows `amberText` (amber for text);
The New entry button demo imports `lib/shared/dock/new_entry_button.dart` (the phone dock moved it out of `app_shell.dart`);
States audit (state demos);
Ticket 55 (the hero card demo reads the hero ink through the theme);
Ticket 196 (Graphite colours on the hero card);
Ticket 194 (Ledger page, ProfileAvatar and NewEntryButton demos); Ticket 182 (a Wide screens section shows the window classes and widths); PR #13 (introduced in `099706c`); PR #28 (account card demos).

HIG audit wave 3 (H8, H12, H19, P7, W1): Debug screen uses `LucideIcons.*` only.
