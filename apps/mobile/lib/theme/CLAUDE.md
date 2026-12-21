# Theme
Purpose: single source of colours, spacing, radii, sizes, gradients and the Material theme.

## Files
- tokens.dart: `AppColors`, the Graphite palette (dark: near-black page, grey cards, warm off-white ink, off-white `primary` with dark `onPrimary`; light: soft grey page, white cards, black `primary` with light `onPrimary`; `link` and `hero` are the warm ember accent (today and the one primary action only), `want` is the Wants bucket's own slate-violet data colour (#6C63C9 light 4.92:1 on `card`, #A59CF5 dark 7.02:1; `test/contrast_test.dart`; the same value is `want` in the web `ui-tokens`, with a 3:1 fill test); `heroSurface`, `heroSurface2`, `heroInk`, `heroInk2`, `heroLine`, `heroBar` are the hero card per theme, `heroHome*` / `heroPlan*` (Start, End, Link) are retired washes, now equal to the solid `heroSurface` (ink for `heroPlanLink`), so `HeroTint`, `heroStops` and `onHeroTint` change nothing; the web copy in `packages/ui-tokens` still has the washes; `onHeroCard` swaps the hero ink into `ink` / `ink2`), `AppRadii`, `RowColors` (deprecated for chips: `RowIcon` and `TileIcon` are neutral; only meaningful colour, audit K1), `AppFixed`, `AppGradients` (account and network card colours are dark metals and jewel tones with no blue, white text at 4.5:1 on both ends, checked in `test/home_redesign_test.dart`), `AppFixed.graphite`, `glowEmber`, `glowSlate` (the always-dark sign-in backdrop and the tour's page light only, never the hero card), `CardArt`, `AppSizes`, `AppSpace`, `AppShadows` (`hero`: small neutral shadow in light, none in dark), `AppBreakpoints` (compact under 600, medium 600 to 840, expanded 840 and up; `shortHeight` 480) and `AppLayout` (column caps 640 and 720, form sheet 560, rail 76 wide with 64 tall tabs and a 12 inset, `bottomRoom` 32).
- app_theme.dart: `buildTheme(Brightness)`, the text theme (all 15 roles set; the scale 34 / 24 / 20 / 17 / 16 / 15 / 13 / 12 in `docs/guidelines/design.md` section 4: Bricolage `displaySmall` 34/600 (tracking -0.4) and `headlineSmall` 24/600 (Bricolage ships no Medium file), Inter for the rest (`titleLarge`, `titleMedium`, `labelLarge` 500), tracking 0 at 17 and below, no 700; w600 is rationed to the page title and the page figures; `displayLarge`, `displayMedium`, `headlineLarge`, `headlineMedium` copy `displaySmall`), `MoneySize` (home 56, hero 48, display 40, large 28, medium 20, row 16, small 13; tracking home -0.5, hero -0.4, display -0.2, large -0.2, else 0, so the U+2212 minus and the ₹ never touch (`test/formats_type_test.dart` measures the gap); `BricolageGrotesqueDisplay` from 40, `BricolageGrotesque` at 28, Inter below; w600 on home, hero, display and `large` (Bricolage, no Medium file), w500 on medium, row and small; all tabular) and `moneyFor(context, MoneySize.row, {color, weight})` and `rowTitleStyle(context)` (bodyLarge 16/500, the title of every list row); the old free-size `moneyStyle` is gone; `kMonoFamily` (JetBrains Mono Regular, raw SMS text only); switches take the primary pair when on (off-white track and dark thumb in dark, the reverse in light); dark cards carry a hairline edge; pins every `ColorScheme` role and the snackbar, dialog and selection colours explicitly.

- page_transitions.dart: `AppPageTransitionsBuilder`, the Android page push (Material 3 fade-forwards on push and pop, 350 ms; a short fade under "remove animations"; the system predictive-back peek needs `android:enableOnBackInvokedCallback="true"` in the manifest, not set yet: every PopScope/canPop site needs a check first). `buildTheme` wires it for Android and keeps Cupertino for iOS, and sets the native `InkRipple` splash.

## Motion
Tokens live in `lib/shared/motion.dart` (`Motion.fast` 150, `base` 300, `slow` 520, `open` 350, `close` 220; curves `enter`, `exit`, `settle`, `spring`), described in `docs/guidelines/design.md` section 11. The theme only wires them: page transition, ripple. Anything that opens uses them through `Motion.of(context, ...)`; `test/motion_test.dart` pins values, the transitions and reduced motion.

## Talks to
- Used by every screen through the theme; no providers, no network. `lib/app.dart` picks the brightness from `themeModeProvider`.

## Rules and gotchas
- Dialogs: `dialogTheme` cannot hold title or content padding (Flutter shrinks it to 1/3 at 2x), so use `AppAlertDialog`; Cancel is ink (`dialogActionStyle`), never the ember.
- `tokens.dart` is the only file allowed to contain `Color(0x...)` (`test/design_system_test.dart`).
- `amber` (3.99:1 on white) is for icons, dots and bars only; text uses `amberText` (light #935800, dark #FFB547), checked on bg, card and card2. `test/typography_test.dart` bans `copyWith(color: c.amber`.
- Text colours must keep 4.5:1 contrast in both themes (`test/contrast_test.dart`); ink2 and ink3 stay at least 1.6:1 apart and ink and ink2 1.7:1 (light ink2 #48484E, ink3 #686870; dark ink2 #B8B8BE, ink3 #909096; ink3 sits at the 4.5:1 floor on card2 so only ink2 can move; the web tokens in `packages/ui-tokens` still have the old ink2).
- No hand-set `fontSize:`, `letterSpacing:` or w700/w800 outside this folder; `test/typography_test.dart` pins the scale, the 12 floor and the `MoneySize` table and scans all of `lib` (not `*.g.dart`; only avatar initials and the card-art wordmark are allowlisted).
- Fonts: Inter Regular/Medium/SemiBold (no Bold: nothing renders Inter at w700, `test/typography_test.dart`), Bricolage SemiBold only (no Bold files: nothing renders 700), JetBrains Mono Regular only.
- Layouts must survive 200% text.
- Do not derive toast colours from `ink`/`bg`; they swap per theme and made Undo invisible in dark. Use the toast tokens.
- Changing tokens: update `docs/design-system.md` (table "How to change something") and the design system artifact in the same change.

## Tests
- `test/typography_test.dart`, `test/contrast_test.dart`, `test/theme_audit_test.dart` (every scheme pair, component themes, snackbar and dialog in both themes), `test/design_system_test.dart`, `test/app_test.dart`.
- `docs/qa-matrix.md` rows 18, 24, 59.

## Last changed
Design audit T5/T6/T7: `MoneySize` tracking loosened (home -0.5, hero -0.4, display -0.2, large -0.2, medium 0), `MoneySize.row` 16, `rowTitleStyle`; ink2 darker in light (#48484E) and lighter in dark (#B8B8BE) so ink2 and ink3 are 1.6:1 apart (the Android widget colours follow).
Design audit group 1: `AppSizes.tapTarget` 48, `dialogTheme` `actionsPadding` 24 (the title and content padding is fixed by `AppAlertDialog`, `lib/shared/dialogs.dart`: Flutter scales those itself);
Typography step 1 (one scale and `MoneySize`, light ink3 #686870, JetBrains Mono Regular only);
Phone dock tokens (`AppLayout.dockHeight`, `dockGap`, `dockBottom`, `dockPad`, `dockCollapsed`; `AppSpace.tabBarClearance` now derives from them, `lib/shared/dock/`);
Ticket 55 (the hero card follows the theme: per-theme hero roles in `AppColors`, `AppShadows.hero`; `AppGradients.hero`, `heroInk`, `AppFixed.grain` removed);
Ticket 196 (Graphite palette; hero card grain and light replace the ledger lines);
Ticket 194 (Ledger palette, Bricolage Grotesque, ledger page tokens);
Ticket 192 (`AppLayout.detailPane`);
Ticket 184 (`AppLayout.contentTwoColumn`);
Ticket 182 (`AppBreakpoints`, `AppLayout`);
PR for ticket 168 (Munshi tokens, since removed); PR for ticket 103 (card palette, `AppColors.hero` is now a warm gold accent); PR #35 (toast and link tokens, theme audit); PR #28 (gradients and card art); PR #13 (AA contrast fix).

Spacing group 6 (S10): `AppSpace.tabBarClearance` = dock height + dock bottom + `AppSpace.l` (112): the last card ends a full group gap above the dock. `switchTheme` draws `fieldBorder` (3:1 on bg, card, card2) as the off track outline, none when on, so an off switch shows on a `card2` group; tested in `test/contrast_test.dart`.
