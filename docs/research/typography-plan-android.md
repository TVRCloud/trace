# Android typography plan (2026-12-15)

The plan for fixing type hierarchy in the Flutter app (`apps/mobile`). **No app code has been written yet.** Work starts when the owner says "go".

Inputs:
- the audit `docs/research/typography-audit-android.md` (6/10), checked again here against the code at `0dd4967`, after the loading-shift work in `411e981` and `22e2e69`;
- the web result in `b7228c2` and `docs/research/typography-audit-web.md`;
- Material 3 type roles, Apple's large-title convention, Android 14 non-linear font scaling, and the `frontend-design` skill's hierarchy rules (one bold element per screen and quiet type around it; no all-caps labels; no monospace for small data labels).

Mobile keeps the old app's screens, layouts and flows. This plan changes only the type: size, weight, line height, tracking, colour role and font files.

## 1. Owner decisions

1. **Page title size.**
   - **Option A (recommended): keep 34.** The page title is Android's collapsing large title (`LargeTitleScaffold`, which collapses into a 17 bar title). That pattern needs one clearly dominant size, and 34 is both the native large-title size and the old app's look.
   - **Option B: match the web's 28.** Every step below 28 stays the same, so either option works with the rest of the plan.
2. **Weight 700.** Recommended: use 700 only for the page title (Bricolage). Every other style uses 400, 500 or 600, as on the web.
   - Money goes to 600 everywhere. The Home hero is already 600.
   - This means `Inter-Bold.ttf` (410 KB) can be removed.
   - If the owner picks Option B with 600 for the title, both Bricolage Bold files (180 KB) can go too.
3. **ink3 in dark.**
   - Light: ink3 becomes the web's `#686870`. It is then 1.34:1 away from ink2 (today 1.15:1) and still 4.58:1 or better on `card2`.
   - Dark: recommended to keep `#909096`. It is already 1.31:1 away from ink2. The web's `#9A9AA0` would cut that to 1.16:1.
   - So in dark, mobile and web would differ. The question is whether to align the web dark ink3 later (a separate web change).

## 2. What the code does today (checked against the audit)

Counts are over `lib/`. In brackets: the audit's count.

| Thing | Now | Notes |
|---|---|---|
| `fontSize:` | 44 (35) | 39 outside `lib/theme`. Biggest groups: `features/home` 12, `shared` 10, `activity` 6, `auth` 4, `onboarding` 3 |
| `fontWeight:` | 79 (73) | Spread: w400 6, w500 29, w600 42, **w700 31, w800 5** |
| `TextStyle(` | 19 (23) | 11 of them in `shared` |
| `letterSpacing:` | 9 | 7 outside the theme |
| `moneyStyle(` / `displayMoney(` | 42 / 23 | **17 distinct money sizes:** 13, 14, 15, 16, 17, 20, 24, 26, 28, 30, 32, 34, 36, 40, 48, 52, 56 |
| Theme role reads (`t.x` / `textTheme.x`) | bodySmall 175, bodyMedium 89, titleSmall 58, bodyLarge 44, labelLarge 30, titleMedium 25, labelMedium 23, labelSmall 13, titleLarge 12, displaySmall 6, headlineSmall 5, headlineMedium 2 | |
| `TextScaler.noScaling` | 3 | Only `activity_controls.dart:253` (the filter badge) is wrong. `tiles.dart:109` (avatar initials) and `auth_visual.dart:103` (a decorative mock card) are pictures hidden from TalkBack, so they stay |

### Current theme (`lib/theme/app_theme.dart:116-129`)

| Role | Size / height | Weight | Notes |
|---|---|---|---|
| displaySmall | 34/1.08 | 700 | Bricolage |
| headlineMedium | 28 | 700 | Bricolage |
| headlineSmall | 22 | 600 | Bricolage |
| titleLarge | 20 | 600 | **Bricolage**, which goes against "Bricolage from 24" in the design-system doc |
| titleMedium | 17 | 600 | |
| titleSmall | 15 | 600 | |
| bodyLarge | 17 | 400 | |
| bodyMedium | 15 | 400 | ink2 |
| bodySmall | 13 | 400 | ink3 |
| labelLarge | 17 | 600 | |
| labelMedium | 13 | 500 | ink2 |
| labelSmall | 12 | 500 | ink3 |

- displayLarge, displayMedium and headlineLarge are **not set**. If used, they fall back to Material's 57/45/32 defaults.
- Every role up to 17 has negative tracking (-0.1 to -0.4).
- `labelLarge` 17 is overridden to 16 in the three button themes (`:184,198,208`) and in `unmatched_messages_screen.dart:243`, `update_sheet.dart:233` and `onboarding_screen.dart:148`.

### Audit findings, rechecked

All of these still hold. Line numbers have moved.

1. **Home hero.** `_heroStyles` (`home_hero.dart:417-424`) sets the label at 14/500, the quiet line at 15/400 and the small line at 14/400; the strong line differs from the small one by weight only. The hero also has:
   - the "over" word at 22 in Bricolage (`:250-257`);
   - axis labels at 11 (`home_hero_parts.dart:121`);
   - the "Plan your month" row at 15/600 over 13 (`home_hero_parts.dart:194-195`; `home_hero.dart:524-528`).
2. **Figures as big as the page title.**
   - Budgets: 34 (`budgets_screen.dart:461-464`).
   - Card detail: 34 (`card_detail_screen.dart:244` skeleton, `:306`).
3. **17 does three jobs:** `titleMedium`, `bodyLarge` and `labelLarge`.
4. **ink2 and ink3 are too close:** 1.15:1 apart in light, 1.31:1 in dark (`tokens.dart:145-146,187-188`).
5. **Heavy labels:**
   - `pills.dart:39,208,218`
   - money day totals at w800 in `link` (`activity_widgets.dart:53`)
   - `credit_cards_screen.dart:132`
   - `card_detail_screen.dart:139`
   - `plan_screen.dart:322,637`
   - `budgets_screen.dart:639`
   - `plan_setup_widgets.dart:50,290`
   - `txn_kind_switch.dart:67`
   - `txn_sheet_parts.dart:61,172`
   - `txn_form.dart:301` (w800)
6. **Transactions header.**
   - Hand-set at 14: `activity_controls.dart:105,147`.
   - Info line uses `infoFontSize`: `activity_info_line.dart:90,185,257`.
   - The filter badge is 11/w700 with `noScaling` (`activity_controls.dart:253-254`).
7. **Tracking and fonts.**
   - Small sizes have negative tracking (theme, above).
   - JetBrains Mono ships five weights (1.36 MB) for one use: raw SMS text at 13/400 (`messages.dart:101`).
   - `docs/guidelines/design.md:74` still describes Expo (`<Text variant>`, `textStyle()`, `moneyText()`), and so does `:94` (React Native squircles).

### Missed by the audit
- **Row amounts are bold.** `moneyStyle` defaults to w700, so every row amount is Inter Bold. On the web, a row amount is 600.
- **Inconsistent hero weights.** `displayMoney` is w700 (`motion.dart:286-287`), but the Home hero is w600 with its own tracking (-1.6).
- **Action links set by hand.** The `SectionHeader` action and `review_screen.dart:377` hand-set link text to 15.
- **Section titles cut off.** `SectionHeader` titles get one line (`section_widgets.dart:77`), and so do sheet titles (`sheets.dart:237`). At 200% text that clips real words.
- **More heavy text.** The strong action in sheets is w700 (`sheets.dart:261`), and so is the dialog action (`dialogs.dart:24`). Search highlights are w800 (`time_labels.dart:96`).
- **Dock text at 11.** The dock tab label is 11 (`dock_tab_button.dart:78`, capped at 1.3x), and so is the collapsed pill's count (`collapsed_pill.dart:47`).
- **Sheet title too small.** The sheet title is `titleMedium` 17, the same as row titles inside the sheet.
- **Auth titles set by hand.** Auth overrides the title sizes to 38 and 24 (`auth_widgets.dart:212-213`). The onboarding title is 32 (`onboarding_screen.dart:211-214`), and the splash wordmark is 22 (`splash_overlay.dart:76`).

## 3. Target scale

- Sizes are in sp, with line height as a multiplier.
- Tracking is 0 at 17 and below, as on the web ("no tracking below 1.25rem").
- Bricolage is used only from 24 up, which matches the design-system doc.

| Role | Font | Size / height | Weight | Tracking | Colour | Used for |
|---|---|---|---|---|---|---|
| `displaySmall` | Bricolage | 34/1.1 (28/1.15 if Option B) | 700 | -0.8 | ink | Page title (one per screen, `LargeTitleScaffold`), auth and onboarding titles |
| `headlineSmall` | Bricolage | 24/1.2 | 600 | -0.3 | ink | Sheet and dialog title, Settings name, Lock, compact auth title |
| `titleLarge` | **Inter** | 20/1.25 | 600 | -0.2 | ink | Section header, error and empty screen title |
| `titleMedium` | Inter | 17/1.3 | 600 | 0 | ink | Card title, collapsed bar title, sub-section |
| `titleSmall` | Inter | 15/1.3 | **500** | 0 | ink | Row title (web: row title 15/500) |
| `bodyLarge` | Inter | 16/1.45 | 400 | 0 | ink | Inputs, intro paragraphs, sheet body |
| `bodyMedium` | Inter | 15/1.45 | 400 | 0 | ink2 | App body, secondary line |
| `labelLarge` | Inter | 16/1.25 | 600 | 0 | ink | Buttons, toast, tabs (no more 16 overrides) |
| `labelMedium` | Inter | 13/1.3 | 500 | 0 | ink2 | Chips, segmented pills, field labels, group headers (at 600) |
| `bodySmall` | Inter | 13/1.4 | 400 | 0 | ink3 | Row subtitle, meta, footers |
| `labelSmall` | Inter | 12/1.3 | 500 | 0 | ink3 | The floor: badges, chart ticks, dock labels, counts |

- **Unused roles:** `displayLarge`, `displayMedium`, `headlineLarge` and `headlineMedium` become copies of `displaySmall`. A stray use then never shows a Material default.
- **Size steps:** 34 / 24 / 20 / 17 / 16 / 15 / 13 / 12, eight in all (today: 8 theme sizes plus 9 hand-set ones). Each heading level is about 1.2x the next one down. Row title and body share 15 but differ in weight and colour.
- **Same as the web:** card title 17/600, row 15/500, body 15, meta 13 and the 12 floor match the web exactly. Section 20/600 Inter matches the web's h2. Only the page title (34 against 28) and sheet titles (24 against 22) differ.

### Money (`MoneySize`, in `app_theme.dart`)

A new enum replaces the free `size:` double. Every figure is tabular.

| Size | sp | Font | Weight | Tracking | Where |
|---|---|---|---|---|---|
| `home` | 56 | Bricolage Display | 600 | -1.4 | Home hero only (the one exception) |
| `hero` | 48 | Bricolage Display | 600 | -1.2 | Plan hero, Accounts net worth, amount field in sheets (`sheet_kit.dart:127`) |
| `display` | 40 | Bricolage Display | 600 | -1.0 | Plan month and net worth, Weekly recap, Credit cards total, **Budgets (34 to 40)**, **card detail (34 to 40)**, receipt (36 to 40) |
| `large` | 28 | Bricolage | 600 | -0.6 | Breakdown sheet, Plan figures (24 to 28), card rows (26 to 28), Home spending card (32 to 28), currency mark in sheets (32 to 28), onboarding and auth pictures (30 to 28) |
| `medium` | 20 | Inter | 600 | -0.2 | Card face balance, month sheet, keypad |
| `row` | 15 | Inter | 600 | 0 | Every row amount, `AmountText` default (14, 16 and 17 become 15) |
| `small` | 13 | Inter | 500 | 0 | Day totals (`time_labels.dart:72`), sheet field hints (14 to 13) |

- **API.** `moneyStyle(context, MoneySize.row, {color})`. `displayMoney` becomes a thin alias, and `AmountText.size` takes a `MoneySize`.
- **Migration.** The old `size: double` form stays working, deprecated, until both feature agents are done. Then the lead removes it, so features keep compiling in between.

### Where each role goes

| Element | Role |
|---|---|
| Page title (all tab and pushed screens) | `displaySmall`, from `LargeTitleScaffold` or `DetailScaffold` only |
| Collapsed bar title | `titleMedium` |
| Sheet and dialog title (`sheets.dart:237`, dialogs) | `headlineSmall`, maxLines 2 |
| Section header (`SectionHeader`) | `titleLarge`, maxLines 2; action link `labelLarge` in `link` (no 15 override) |
| Card title, sub-section | `titleMedium` |
| Group header above rows (`rows.dart:201`) | `labelMedium` 600 ink2 (web: footnote 600) |
| Row title / subtitle | `titleSmall` / `bodySmall` |
| Row amount | `MoneySize.row` |
| Key figure in a card or page | `MoneySize.display` or larger; label above it `labelMedium` ink2 |
| Body text, helper text | `bodyMedium` |
| Inputs | `bodyLarge`, label `labelMedium` |
| Chips, pills, segmented | `labelMedium` (selected 600, not 700) |
| Buttons, toast | `labelLarge` |
| Badges, counts, chart ticks, dock labels | `labelSmall` (12) |
| Empty states | title `titleLarge`, text `bodyMedium`, action `labelLarge` |
| Errors (`screen_error.dart`) | title `titleLarge`, text `bodyMedium`, reference `bodySmall`; the raw `TextStyle(fontSize: 16)` at `:48` becomes `bodyLarge` |
| Inline field error | `bodySmall` in expense (no 13 override) |
| Raw SMS text | `bodySmall` in `kMonoFamily`, Regular only |

### Rules (become `docs/guidelines/design.md` section 4, mobile part)
1. **One page title per screen.** No other text reaches 34 except money.
2. **A figure is never smaller than the heading above it.** Page heroes are 40 or more against the 34 title; figures in cards are 20 or more against the 17 card title. A row amount equals its row title in size and is heavier.
3. **Weights:** 400, 500 and 600. 700 is only for the page title (decision 2). No 800.
4. **Floor:** 12 sp, with no exceptions. The 11s at the dock, the dock count, the hero axis and the filter badge go to 12.
5. **200% text without clipping.**
   - Headings and sheet titles wrap to 2 lines.
   - Rows wrap or stack (`Wrap`, `Flexible`), and hero figures keep their `FittedBox` scale-down.
   - Only decorative pictures hidden from TalkBack may use `noScaling`.
   - Android 14+ scales large text less (non-linear); tests use the stricter linear 2x.
6. **Digits:** tabular figures for every money figure and for changing counts and percents (ring labels, the hero's strong line).
7. **Colour roles:** ink (primary), ink2 (secondary), ink3 (meta). They must be visibly different, and all must pass 4.5:1 on bg, card, card2 and the hero stops (`test/contrast_test.dart`).
8. **Case:** sentence case. No uppercase labels, no italic emphasis, no tracked small text.

## 4. Changes, screen by screen

**Theme and fonts (`lib/theme`, `pubspec.yaml`, `assets/fonts`)**
- New text theme as in section 3. Set all 15 roles.
- Remove the button overrides at `:184,198,208` (no longer needed once `labelLarge` is 16).
- Add `MoneySize`. Make `moneyStyle` default to w600. `displayMoney` (`motion.dart:286`) moves into the theme as an alias.
- Rename `kMoneyFamily` to `kMonoFamily` and keep `JetBrainsMono-Regular.ttf` only (saves about 1.09 MB).
- If decision 2 holds, remove `Inter-Bold.ttf` (410 KB). A test fails the build on any Inter w700.
- `tokens.dart`: light ink3 becomes `#686870`. Dark stays, per decision 3.

**Shared widgets (`lib/shared`)**
- `SectionHeader`: maxLines 2; drop the action link's 15 override.
- Sheet title: `headlineSmall`, maxLines 2. Strong action at 600 (`sheets.dart:261`).
- `dialogs.dart:24`, `unsent_prompt.dart:53`: 600.
- Pills (`pills.dart:39,77,208,218`): `labelMedium`, selected 600, no 14 override.
- `rows.dart`:
  - `:201` group header becomes `labelMedium` 600.
  - `:244` letter glyph becomes `titleSmall` 600.
  - `:317` and `:350` stay on theme roles.
- `time_labels.dart:72` becomes `MoneySize.small`. The highlight at `:96` goes w800 to 600.
- Dock (`dock_tab_button.dart:78`, `collapsed_pill.dart:28,47`): the tab label goes to `labelSmall` 12; the collapsed pill's name goes from 14 to `titleSmall` at 600 (15); its count goes to 12.
- `messages.dart:101`: `bodySmall` in `kMonoFamily`.
- `screen_error.dart:48`: `bodyLarge`.
- `section_widgets.dart` `AmountText`: takes a `MoneySize`.
- `sheet_kit.dart:127,139`: `hero` and `large`.
- `premium.dart` `HeroFigure`: callers pass a `MoneySize` style.
- `skeleton.dart:266,369`: follow the new roles, so skeleton heights still match (`skeleton_match_test.dart`).
- `profile_button.dart:81-82` and `tiles.dart:110`: avatar initials stay sized to their circle, at 600.

**Home (`features/home`)**
- Hero styles (`home_hero.dart:417-424`):
  - label `labelMedium` (13/500 heroInk2);
  - figure `MoneySize.home`;
  - "of" line `bodyMedium` (15);
  - small lines `bodySmall` 13 in heroInk2;
  - strong line `titleSmall` 600, tabular.
  - This gives three sizes (15, 13 and the figure) instead of 14/15 with weight-only steps.
- "over" (`:250-257`): `titleLarge` in heroInk2, not hand-set Bricolage 22.
- Axis labels (`home_hero_parts.dart:121`): `labelSmall` 12.
- "Plan your month" rows (`home_hero_parts.dart:194-195`, `home_hero.dart:524-528`): `titleSmall` 600 link over `bodySmall`.
- Account card (`account_card.dart:129,138,155,159`): balance `medium`, meta `bodySmall` (no 13 override).
- `account_card_art.dart:111-114` (the network wordmark drawn on the card): stays a sized picture, at 600.
- `spending_card.dart:47,144`: `large` and `row`.
- `month_sheet.dart:55`: `medium`.
- `capture_log.dart:189`: `row`.

**Transactions (`features/activity`)**
- Header (`activity_controls.dart:105,147`): `labelLarge` (16/600), no 14 overrides.
- Filter badge (`:253-254`): `labelSmall` 12/600, scales with text. The badge becomes a min-size pill that grows.
- Info line (`activity_info_line.dart:90,185,257`): drop `infoFontSize`; use `bodyMedium`, with the chip parts in `labelMedium`.
- Day totals (`activity_widgets.dart:53`): `MoneySize.small` in ink2, 500, no longer w800 link.
- Rows (`ledger_row.dart:66,72,74`): `row`.
- Receipt (`ledger_receipt_parts.dart:70`): `display`.
- Entry sheet (`txn_kind_switch.dart:67`, `txn_sheet_parts.dart:61,172`, `txn_category_grid.dart:158`): 600 for selected, money `hero`.

**Accounts (`features/accounts`)**
- `accounts_hero.dart:148,531`: `hero` and `row`.
- `accounts_screen.dart:598,842`: `row`.
- `account_sheet_fields.dart:250`: `small`.
- `account_pick_widgets.dart:70`: selected 600.

**Credit cards (`features/credit_cards`)**
- `credit_cards_screen.dart:132`: label to 600; `:146` stays `display`; `:304,405` go 26 to `large`; `:375` skeleton follows.
- `card_detail_screen.dart:139`: label to 600; `:244,306` go 34 to `display`; `:153,216,366` go to `row`.

**Plan (`features/plan`)**
- `plan_screen.dart:322` (ring label): `labelLarge` 600, tabular.
- `plan_screen.dart:333,391` stay `display`.
- `plan_screen.dart:637` goes to 600.
- `plan_screen.dart:646-652` (24) goes to `large`.
- `plan_hero.dart:44` stays `hero`.
- `breakdown_sheet.dart:103,173` stay `large`; `:239` goes to `row`.
- `plan_setup_widgets.dart:50,290`: 600. `plan_setup_widgets.dart:92`: `row`.

**Budgets (`features/budgets`)**
- `budgets_screen.dart:461-464`: 34 to `display`.
- `budgets_screen.dart:639`: 600.
- `budget_sheet.dart:533`: `row`.

**Bills (`features/recurring`)**
- `recurring_row.dart:87,252`: `row`.

**Trends (`features/trends`)**
- `trends_chart.dart:241`: selected 600; ticks to `labelSmall` 12.

**Weekly recap (`features/weekly_review`)**
- `weekly_review_screen.dart:437`: `display`.

**Review (`features/review`)**
- `review_screen.dart:377`: drop the 15 override.
- `review_widgets.dart:113,143,168,170`: `row`; pill 600.
- `txn_form.dart:301`: w800 to 600, `hero`.

**Notifications (`features/notifications`)**
- `notifications_screen.dart:347`: unread is 600 plus an unread dot, not 700.
- `notification_settings_screen.dart:134`: button text from the theme.

**Settings and sub-screens (`features/settings`)**
- `settings_screen.dart:409` stays `headlineSmall` (now 24).
- `battery_screen.dart:99`: 600.
- `unmatched_messages_screen.dart:243`: drop the 16 override.

**Auth, onboarding, splash, lock, update**
- `auth_widgets.dart:107` (15 label): `labelMedium`.
- `auth_widgets.dart:183` (13 error): `bodySmall` expense.
- `auth_widgets.dart:212-213`: `displaySmall` and `headlineSmall`, with no 38 or 24 overrides.
- `auth_visual.dart:117`: `large`.
- `onboarding_screen.dart:148,211-214,386,391,439,477,595`: title `displaySmall`, Skip `labelLarge`, emphasis 600, money `row` and `large`.
- `splash_overlay.dart:76-77`: the wordmark stays a sized picture (`headlineSmall`, no custom tracking).
- `lock_screen.dart:89`: `headlineSmall`.
- `update_sheet.dart:233`: drop the 16 override.

**Design system screen (`features/design_system`)**
- Show the new roles and every `MoneySize` (drop the 52 and 22 samples at `:73,204-205,458-460`).

## 5. Docs
- **`docs/guidelines/design.md`.**
  - Replace the Expo line at `:74` and the "Flutter app keeps its own scale" line at `:84` with a mobile table (section 3) and the rules.
  - Fix the React Native squircle text at `:94` to describe the Flutter shapes.
- **`apps/mobile/docs/design-system.md`:**
  - rule 3 at `:52-55`: tracking only from 20 up;
  - the Type row at `:168`;
  - "Money screens" type at `:131-132`;
  - the dock text at `:200`: 12 / 15 instead of 11 / 14.
- **CLAUDE.md files:** `lib/theme/CLAUDE.md`, `lib/shared/CLAUDE.md`, and each touched feature's `CLAUDE.md` plus its `docs/feature-map.md` row (`scripts/check_feature_docs.sh`).
- **Design system artifact:** refresh it to match.
- **`docs/qa-matrix.md`:** add rows for a phone check at 200% (Android 14 non-linear) on Home, Transactions, a sheet and the dock.
- **`docs/progress.md` and `docs/handover.md`:** update both.

## 6. Tests
- **New `test/typography_test.dart`:**
  - (a) Scans `lib/**/*.dart` for `fontSize:`, `letterSpacing:` and `FontWeight.w700`/`w800` outside `lib/theme/`. There is a short allowlist: avatar initials (`tiles.dart`, `profile_button.dart`), the card art wordmark and the splash wordmark. The test fails on anything new, the same way the raw-colour rule in `test/design_system_test.dart` works.
  - (b) Checks every theme role's size against the table, the 12 floor and tracking 0 at 17 and below.
  - (c) Checks that every `MoneySize` uses tabular figures and that `MoneySize.display` is at least `displaySmall`.
- **`test/contrast_test.dart`:**
  - ink3 4.5:1 on bg, card, card2 and the hero stops;
  - a new check that ink2 and ink3 are at least 1.25:1 apart in both themes.
- **Existing tests:** run `skeleton_match_test.dart` and all four `no_shift_*` tests (skeleton heights follow the new roles); `large_title_test.dart`, `dock_test.dart` and `home_hero_test.dart` may need updated sizes.
- **Goldens:** all of `test/goldens/screens` (104 PNGs: 26 screens × light/dark × 1x/2x) will change. Look at a sample first: Home, Transactions, Plan and a sheet, in both themes at 2x. Then redraw with `flutter test --tags goldens --update-goldens`.
- **Look check:** render `tool/shots/shots_test.dart` and look at it in light, dark and 200% (`apps/mobile/CLAUDE.md`).
- **Gate:** `flutter analyze` must report no issues, and `flutter test --exclude-tags goldens` must pass. No servers and no emulator (the owner runs them).

## 7. Who does what (code by Sonnet agents, `model: "sonnet"`; lead plans, reviews, commits)

No two agents touch the same file. Each step is reviewed, then committed separately on `develop`.

| Step | Agent | Files | Starts after |
|---|---|---|---|
| 1 | **A: theme, shared, fonts, tests, docs** | `lib/theme/**`, `lib/shared/**`, `features/design_system/**`, `pubspec.yaml`, `assets/fonts/`, `test/typography_test.dart`, `test/contrast_test.dart`, `docs/guidelines/design.md`, `apps/mobile/docs/design-system.md`, `lib/theme/CLAUDE.md`, `lib/shared/CLAUDE.md` | go |
| 2 | **B: home, activity, auth, onboarding, splash, lock, update, review** | those `lib/features/*` folders, their `CLAUDE.md` files and feature-map rows | 1 |
| 2 | **C: accounts, credit cards, plan, budgets, recurring, trends, weekly recap, notifications, settings** | those `lib/features/*` folders, their `CLAUDE.md` files and feature-map rows | 1 (runs at the same time as B) |
| 3 | Lead | remove the deprecated `moneyStyle(size:)`; run the gate and goldens; redraw; code review; qa-matrix, progress, handover | 2 |

- **Merging the feature-map edits:** B and C both edit `docs/feature-map.md`. To keep them apart, each agent returns its rows to the lead, and the lead writes them in step 3.
- **Commits:**
  - `feat(mobile): one type scale and money sizes` (step 1);
  - `feat(mobile): type hierarchy on ...` (steps 2B and 2C);
  - `test(mobile): redraw goldens for the type scale` (step 3).
  - The release becomes a minor version.

## 8. Android audit rule
Every agent also runs the inherited-code checklist in `apps/mobile/CLAUDE.md` on the files it touches:
- transport and logging;
- secrets at rest;
- permissions;
- no dead controls;
- 200% text;
- no mock data.

The font removal touches `pubspec.yaml`, so step 1 also runs `flutter pub outdated` and checks for advisories. Anything that can't be fixed in this change goes into `docs/progress.md` open items.

## Sources
- Material 3 type scale tokens: https://m3.material.io/styles/typography/type-scale-tokens
- Material 3 typography summary (15 roles and sizes): https://astordev.github.io/articles/material-typography
- Compose Material 3 `Typography`: https://developer.android.com/reference/kotlin/androidx/compose/material3/Typography
- Flutter `TextTheme`: https://api.flutter.dev/flutter/material/TextTheme-class.html
- Flutter, Android 14 non-linear font scaling: https://docs.flutter.dev/release/breaking-changes/android-14-nonlinear-text-scaling-migration
- Flutter `TextScaler`: https://api.flutter.dev/flutter/painting/TextScaler-class.html
- Android 14 non-linear font scaling: https://developer.android.com/about/versions/14/features#non-linear-font-scaling
- Apple HIG, typography (large titles, Dynamic Type): https://developer.apple.com/design/human-interface-guidelines/typography
- WCAG 2.2, 1.4.3 contrast: https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html
- WCAG 2.2, 1.4.4 resize text: https://www.w3.org/WAI/WCAG22/Understanding/resize-text.html
- Inter dynamic metrics (tracking by size): https://rsms.me/inter/dynmetrics/
- Practical Typography, all caps: https://practicaltypography.com/all-caps.html
- Trace: `docs/research/typography-audit-android.md`, `docs/research/typography-audit-web.md`, commit `b7228c2`
