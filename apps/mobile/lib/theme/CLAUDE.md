# Theme
Purpose: single source of colours, spacing, radii, sizes, gradients and the Material theme.

## Files
- tokens.dart: `AppColors`, the Graphite palette (dark: near-black page, grey cards, warm off-white ink, off-white `primary` with dark `onPrimary`; light: soft grey page, white cards, black `primary` with light `onPrimary`; `link` and `hero` are the warm ember accent; `heroSurface`, `heroSurface2`, `heroInk`, `heroInk2`, `heroLine`, `heroBar` are the hero card per theme, `heroHome*` / `heroPlan*` (Start, End, Link) its two washes (`HeroTint`, `heroStops`, `onHeroTint`), mirrored from `packages/ui-tokens`; `onHeroCard` swaps the hero ink into `ink` / `ink2`), `AppRadii`, `RowColors`, `AppFixed`, `AppGradients` (account and network card colours are dark metals and jewel tones with no blue, white text at 4.5:1 on both ends, checked in `test/home_redesign_test.dart`), `AppFixed.graphite`, `glowEmber`, `glowSlate` (the always-dark sign-in backdrop and the tour's page light only, never the hero card), `CardArt`, `AppSizes`, `AppSpace`, `AppShadows` (`hero`: small neutral shadow in light, none in dark), `AppBreakpoints` (compact under 600, medium 600 to 840, expanded 840 and up; `shortHeight` 480) and `AppLayout` (column caps 640 and 720, form sheet 560, rail 76 wide with 64 tall tabs and a 12 inset, `bottomRoom` 32).
- app_theme.dart: `buildTheme(Brightness)`, text theme (Bricolage Grotesque for `displaySmall` to `titleLarge`, Inter for the rest), `moneyStyle` (Inter under 24, `BricolageGrotesque` from 24, `BricolageGrotesqueDisplay` from 40; tabular figures); switches take the primary pair when on (off-white track and dark thumb in dark, the reverse in light); dark cards carry a hairline edge; pins every `ColorScheme` role and the snackbar, dialog and selection colours explicitly.

## Talks to
- Used by every screen through the theme; no providers, no network. `lib/app.dart` picks the brightness from `themeModeProvider`.

## Rules and gotchas
- `tokens.dart` is the only file allowed to contain `Color(0x...)` (`test/design_system_test.dart`).
- Text colours must keep 4.5:1 contrast in both themes (`test/contrast_test.dart`).
- Layouts must survive 200% text.
- Do not derive toast colours from `ink`/`bg`; they swap per theme and made Undo invisible in dark. Use the toast tokens.
- Changing tokens: update `docs/design-system.md` (table "How to change something") and the design system artifact in the same change.

## Tests
- `test/contrast_test.dart`, `test/theme_audit_test.dart` (every scheme pair, component themes, snackbar and dialog in both themes), `test/design_system_test.dart`, `test/app_test.dart`.
- `docs/qa-matrix.md` rows 18, 24, 59.

## Last changed
Phone dock tokens (`AppLayout.dockHeight`, `dockGap`, `dockBottom`, `dockPad`, `dockCollapsed`; `AppSpace.tabBarClearance` now derives from them, `lib/shared/dock/`);
Ticket 55 (the hero card follows the theme: per-theme hero roles in `AppColors`, `AppShadows.hero`; `AppGradients.hero`, `heroInk`, `AppFixed.grain` removed);
Ticket 196 (Graphite palette; hero card grain and light replace the ledger lines);
Ticket 194 (Ledger palette, Bricolage Grotesque, ledger page tokens);
Ticket 192 (`AppLayout.detailPane`);
Ticket 184 (`AppLayout.contentTwoColumn`);
Ticket 182 (`AppBreakpoints`, `AppLayout`);
PR for ticket 168 (Munshi tokens, since removed); PR for ticket 103 (card palette, `AppColors.hero` is now a warm gold accent); PR #35 (toast and link tokens, theme audit); PR #28 (gradients and card art); PR #13 (AA contrast fix).
