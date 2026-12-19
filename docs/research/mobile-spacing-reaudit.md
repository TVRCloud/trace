# Mobile spacing re-audit (Android app)

Date: 2026-12-19. Scope: every route and sheet of `apps/mobile` after the six spacing groups and the three Apple-guideline waves. Pictures from `tool/shots/audit_shots_test.dart` (231, `apps/mobile/build/shots/audit/`) and `tool/shots/adaptive_shots_test.dart` (tablet, split, landscape). Method as in [mobile-spacing-audit.md](mobile-spacing-audit.md): a script finds the visible edge of every block (card edge, glyph row) on the 1x pictures (390 wide, 1 px = 1 dp). Every route and sheet was measured at light 1x; Home, Transactions, Plan, Accounts, Settings, Budgets, Review and Weekly recap also at light 2x (200% text) and dark 1x; every picture was looked at. "Visible gap" is glyph or edge to glyph or edge, so a 16 dp layout gap under a capital-only line reads about 12 to 15. Only deviations over 2 dp from the rule, or things that look off, are listed. Read-only: no code changed.

Rules measured against: `apps/mobile/docs/design-system.md`, "Spacing and rhythm", "Page top", "One trailing rule", "Sheets", "Dock clearance".

## Summary

Rating: 7.5 / 10 (was 6 / 10 on 2026-12-17). The core rhythm now holds almost everywhere: section titles 32 above and 8 below, sibling cards 12, card padding 16, hero 24/24/24/16, row chips 36 and 44 with the 12 gap, text at card edge + 64 / + 72, sheet header 16 to content, pinned action 16 / 16 + safe area, Transactions and Accounts end 22 to 27 above the dock. What is left is a layer of local leftovers: a few screens that skip a shared gap (month steppers touching the hero), shared widgets whose built-in padding gets doubled by callers (`GroupedSection` header), text buttons whose 8 to 12 dp padding moves their visible edge off the column, and a handful of cut or orphaned words.

Counts: 29 findings. High 4, Medium 13, Low 12.

Top findings:

1. R3: the month stepper touches the hero card on Plan and Budgets (0 to 1 dp; rule 12). Plain to see in dark.
2. R4: Transactions All / Spent / Received / Moved: the "All" segment is 32 dp wide (below the 48 dp target), its pill hugs the word (9 / 6 dp), and the four segments are 32 / 50 / 72 / 62 wide.
3. R2: at 200% text the "+ Add" pill covers the end of the "Accounts" title ("Account" shows, the "s" is under the pill).
4. R1: the owner still reads the page top as cramped. Tab roots meet the rule (16 under the capsule row, 14 to 15 visible); pushed pages are 9 to 10 visible from the back button to the title (rule 12); modal X-bar pages put content 10 under the bar (rule 16). Proposal: raise the rule.
5. R5: `GroupedSection` builds in 24 above its label, so a first group under a page title sits 37 to 42 below it (rule 16) and callers that add their own spacer get 39 to 51 between groups (rule 24).

## Findings

### R1. Page top: still tight to the owner, and pushed pages are 2 to 3 dp under the rule (High)

Pictures: every `route_*_light_1x`, `_dark_1x`.

- Tab roots (Home, Transactions, Plan, Accounts): capsule 2 to 50, shadow to 51, first card at 66. Layout gap 16, visible 14 to 15. Meets the rule.
- Pushed pages (Settings, Notifications, Budgets, Bills, Trends, Review, Weekly recap, Categories, Bank messages, Check capture, Keep capture running, Unmatched, Design system): back button glass 2 to 50 (shadow 51), title cap top at 60 to 61. Visible 9 to 10, rule 12. Title baseline (85) to first content (101): 16, meets the rule.
- Modal X-bar pages: see R17 (10 under the bar, rule 16).

The owner said the gap between the top row (bell, avatar, back button) and the page is too small on every page. The numbers now match the rule, so the rule itself is what reads tight at this size: 16 under a 48 dp glass capsule is less than the 24 the page uses between groups.

Code: `lib/shared/large_title_scaffold.dart:79` (`pushedTitleGap`), `:82` (`titleBelow`), `:87` (`tabRootTitleBelow`).

Fix: owner decides the number; proposed values on the 4 pt grid:
- tab roots: first content `AppSpace.l` (24) under the title row, capsule included (`tabRootTitleBelow`).
- pushed pages: title caps `AppSpace.gutter` (16) under the back button (`pushedTitleGap`), and keep 16 from the baseline to content (or 24 to match tab roots).
- update "Page top" in `apps/mobile/docs/design-system.md` and the no-shift tests that pin these offsets in the same commit.

### R2. Accounts title covered by the "+ Add" pill at 200% text (High)

Picture: `route__accounts_light_2x`, `route__accounts_dark_2x`. The title shows "Account"; the final "s" is drawn under the "+ Add" glass pill. Rule (Page top): the title wraps in the width left beside the capsule.

Code: `lib/shared/large_title_scaffold.dart:145`: `controls = TopBarCapsule.width + widget.actions.length * (kMinInteractiveDimension + AppSpace.s)` assumes each title-row action is 48 wide; the "+ Add" pill is a text pill (about 80 dp at 1x, more at 2x).

Fix: measure the actions' real width (lay the action row out once, or give `TopBarAction` a `widthOf(context)` like `TopBarCapsule.width`) and reserve that. Check Budgets and Bills "+ Add" too (they sit on the pushed bar row, so they are fine today).

### R3. Month stepper touches the hero card on Plan and Budgets (High)

Pictures: `route__plan_light_1x`, `route__plan_dark_1x`, `route__plan_budgets_light_1x`, `scrollend_plan_scroll_end_*`.

| Screen | Stepper buttons | Hero top | Gap | Rule |
| --- | --- | --- | --- | --- |
| Plan | 66 to 113 | 114 | 0 to 1 | 12 (siblings) |
| Budgets | 101 to 148 | 149 | 0 to 1 | 12 |
| Weekly recap | 101 to 150 | 161 | 10 | 12 (fine) |
| Trends (segmented control) | 101 to 146 | 159 | 12 | 12 (fine) |

The round buttons' bottom edge sits on the card's top edge; in dark the two glass edges merge.

Code:
- Plan: `lib/features/plan/plan_screen.dart:189-190`: `bar,` then `fade(Column(...))` with no gap (also `:155` and `:172` in the error and skeleton branches).
- Budgets: `lib/features/budgets/budgets_screen.dart:129-130`. The comment ("the 48 row already leaves the hero about 16 under it") is no longer true: the label is centred and the 48 dp buttons fill the row.

Fix: `const SizedBox(height: AppSpace.m)` between the bar and the hero in both screens (all branches, so loading, error and loaded keep the same top), same as Weekly recap. Delete the stale comment.

### R4. Transactions kind switch: "All" is squeezed and below the tap target (High)

Picture: `route__activity_light_1x` (and dark). At 390 dp the row is track (x 16 to 258, 242 wide) + 12 + search (48) + 8 + filters (48).

- Segment widths: All 32, Spent 50, Received 72, Moved 62. "All" is 32 dp wide, under the 48 dp minimum (design-system Rule 4).
- The selected pill is 19 to 51 around a 17 dp word: 9 dp left, 6 dp right, and it nearly touches the track's left edge (3 dp track pad).
- Segments are "label width plus an equal share of the spare room", so the short label gets the smallest segment and the switch looks lopsided.

Code: `lib/features/activity/activity_controls.dart:88-92` (`extra`, `weights`); the row in `lib/features/activity/activity_header.dart:46-75`.

Fix (pick one, A recommended):
- A. Give the switch the full width (358 dp, four equal segments of about 88) and move Search and Filters to the trailing end of the info line row under it ("December so far · ₹49,550 spent" … search, filters), or into the title row beside the capsule as title-row actions.
- B. Keep the row, but make every segment at least `max(label + 2 * AppSpace.m, AppSizes.tapTarget)` and fall back to the "All ▾" pill when four do not fit (the fallback exists at `:84`).

### R5. `GroupedSection` label padding doubles up (Medium)

`GroupedSection` puts 24 (`AppSpace.l`) above its label (`lib/shared/widgets/rows.dart:220`). Two problems follow:

- First group under a page title gets 24 on top of the page's 16. Notifications settings: title baseline 85 to "On this phone" 128, visible 42 (rule 16). Categories: 37 (`route__settings_categories`).
- Callers that add their own spacer before a labelled group double it:
  - `lib/features/settings/categories_screen.dart:123` and `:126`: Spending card to "Income" label 51 (rule 24).
  - `lib/features/review/txn_review_sheet.dart:266`: field group to "From your phone" 51 (rule 24, `sheet_txn_review`).
  - `lib/features/review/capture_resolve_sheet.dart:256`: banner to "From your phone" 39 (rule 24).

Fix: add a `headerTop` (default `AppSpace.l`) to `GroupedSection` (and `SkeletonGroupedSection`), pass `0` for a first group under a page title (Notifications settings, Categories, and check other pushed pages whose first child is a labelled group), and delete the three extra spacers.

### R6. Neutral row chips vanish on sheet groups (Medium)

Pictures: `sheet_month` (Accounts list), `sheet_account_picker`, `sheet_txn_review` ("Account" row). The wallet, bank and card glyphs float with no disc, while the same rows on pages have a 36 dp disc.

Code: `lib/shared/widgets/rows.dart:281`: the neutral `RowIcon` fill is `c.card2`, and a group on a sheet is also `card2` (Rule 11, `SheetSurfaceScope`).

Fix: under `SheetSurfaceScope` use `c.card` (light) / `c.bg` or `line` ring (dark) for the neutral disc, or `Color.alphaBlend(ink 6%, card2)`. One change in `RowIcon`; covers every sheet.

### R7. Switch rows with a two-line subtitle crowd their hairlines (Medium)

Pictures: `route__settings_notifications_light_1x` and dark ("Bills due": subtitle ends 6 dp above the hairline), `sheet_budget_edit` ("Carry over what is left" subtitle ends 6 above the hairline, "Active" title starts 9 below it).

Code: `lib/shared/widgets/rows.dart:441`: vertical padding is `AppSpace.xs` (4) whenever the trailing widget is a `Switch`. That was meant for one-line switch rows (keep them 52); with a 3-line text block the row grows past its 64 minimum and keeps only 4 + 4.

Fix: `vertical: toggle == null || subtitle != null ? AppSpace.s : AppSpace.xs`. Also: the divider in light sheet groups is 231 on 234 (`sheet_budget_edit` y 758), close to invisible; check `line` on `card2` in light.

### R8. Cut text at 1x and 2x (Medium)

- Notifications settings, "Budget near its limit": subtitle "When a budget reaches the percent you chose to be warne…" (`route__settings_notifications_light_1x`). `ListRow` caps the subtitle at 2 lines below 1.3x (`lib/shared/widgets/rows.dart:423`); copy at `lib/features/notifications/notification_settings_screen.dart:36`. Fix: shorter copy ("When a budget reaches your warning level") or let subtitles take 3 lines.
- Check capture, "Capture is off" ("notifications are both …") and "Android may pause capture" ("may pause capture to save…"): the trailing link text ("Open Settings", "See how") is a `Flexible` that takes up to 40% and squeezes the subtitle (`lib/features/settings/check_capture_screen.dart:208-210`). Fix: pass the link as the row's value with `valueBelow: true` (the one trailing rule allows an action under the text at every size).
- Account sheet, "Last 4 digits" helper: "Optional. Up to 10, like 1234, 5678. Matches captu…" (`sheet_account_edit`). `lib/features/accounts/account_sheet.dart:499` lacks `helperMaxLines: 3` (the other helpers in the sheet have it).
- Transactions at 200%: info line "₹49,550 spent · Decem…" (`route__activity_light_2x`), `lib/features/activity/activity_info_line.dart:96` (`maxLines: 1`). Fix: allow two lines past 1.3x (the reserved height already grows with text).

### R9. Text buttons sit 8 to 12 dp off the column they belong to (Medium)

A `TextButton`'s own horizontal padding moves its visible text off the edge it should share.

- Plan split card, "Change split": text at x 44; every other line in the card starts at 32 (`route__plan_light_1x`, y 717). `lib/features/plan/split_card.dart:86-90`, `lib/features/plan/ink_link.dart:17-21`. The hero's "How this is worked out" link does align (x 40), so copy its approach (zero horizontal padding, keep the 48 dp height).
- Review day header, "Confirm all": ends at x 348; amounts and day totals end at 356 (`route__review_light_1x`). `lib/features/review/review_screen.dart:407` (`horizontal: AppSpace.s`).
- Sign in, "Forgot password?": ends at x 354, fields end at 366 (`route__sign-in`). Welcome "Skip" ends at 370 vs the 366 column (`route__welcome`).
- Dialogs: the last action ends about 12 dp inside the body text's right edge (`sheet_dialog_*`). `lib/shared/dialogs.dart` (`AppAlertDialog` actions padding).

Fix: one helper or style for "inline link" with `padding: EdgeInsets.zero` horizontally, `minimumSize: Size(0, AppSizes.tapTarget)`, `tapTargetSize: padded`, used by `InkLink`, Confirm all, Forgot password, Skip; for dialogs, offset the action row by the button padding.

### R10. Budgets bucket headers: off-grid edges and short gaps (Medium)

Picture: `route__plan_budgets_light_1x`.

- Edges: dot at x 20, text at x 38. Rule: section titles at 16, group labels at 32. Nothing else on the page is at 20 or 38.
- Gaps: hero card to "Wants" 21; Food card to "Not sorted" 17. Rule: 32 between sections (or 24 between groups). Header to its card 9 (fine).

Code: `lib/features/budgets/bucket_header.dart:54` (`EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.s, AppSpace.xs, AppSpace.s)`), `lib/features/budgets/budgets_screen.dart:394-397` (`SizedBox(height: AppSpace.s)` between groups), `:391` (`budgetsHeroGapKey` 12).

Fix: header padding `fromLTRB(0, AppSpace.xl, 0, AppSpace.s)` (first one `AppSpace.l` under the hero, or `xl` like a section), drop the extra `SizedBox(height: AppSpace.s)`; dot + 8 + text so the text starts at 34 is still off: either put the dot after the title, or hang the dot in the gutter so the text starts at 16. Update the no-shift keys if they move.

### R11. Bills: first section header twice as far from the title as other pages (Medium)

Picture: `route__plan_recurring_light_1x`. Title glyph bottom 85 to "Coming up" 121: 35. Trends' first control and Review's tabs sit 15 to 16 below the baseline.

Code: `lib/features/recurring/recurring_screen.dart:144` (`top = first ? AppSpace.gutter : AppSpace.xl`). The page already leaves 16 under the baseline (`titleBelow`), so the header's own 16 doubles it. The doc sentence "a first SectionHeader passes top: AppSpace.gutter" causes this.

Fix: `top: 0` for a header that is the page's first child, and reword "Page top" in `design-system.md` ("the page leaves 16 under the title baseline; a first `SectionHeader` passes `top: 0`"). Check other first headers (skeleton at `recurring_screen.dart:105` too).

### R12. Capture-resolve sheet: "Card bill payment" / "Add as transaction" heading (Medium)

Pictures: `sheet_capture_resolve`, `sheet_capture_resolve_2`. Heading at x 20 (rule: 16 bare, 32 in a group), 8 to 12 under the switch helper text above it and 25 above its content, so it reads as belonging to the block above.

Code: `lib/features/review/capture_resolve_sheet.dart:302-306` (`Padding(horizontal: AppSpace.xs)` + `titleSmall`), `:300` (`SizedBox(height: AppSpace.s)` before it).

Fix: `FieldHeading(..., inGroup: true)` with `AppSpace.l` above (the account-sheet rule: a heading block opens 24 below the last control).

### R13. Plan setup sheet: first heading 54 under the header (Medium)

Picture: `sheet_plan_setup`. Header title glyph bottom 113 to "Take-home pay a month" 168. Rule: 16 from the header to the first content (other sheets measure 27 to 31 glyph to glyph).

Code: `lib/features/plan/plan_setup_pages.dart:7-10`: the local `_heading` adds `top: AppSpace.l` to every heading, including the first (`:34`). The doc also says "no per-sheet `_heading` helpers".

Fix: `FieldHeading` directly; `SizedBox(height: AppSpace.l)` only between blocks, none before the first.

### R14. Month sheet: invisible card in light, white cards on a sheet (Medium)

Pictures: `sheet_month_light_1x`, `sheet_month_dark_1x`.

- The Received / Spent / Net block is a `Card` in the sheet's own white, so in light it is invisible and its 16 padding shows as empty space: header to the figures 51 (other sheets 27 to 31). In dark the card shows, so the two themes differ.
- "Where it went" (`SpendingCard`) is a white card with a faint edge on the white sheet, while the "Accounts" group below is `card2` (Rule 11: a group on a sheet is `card2`).

Code: `lib/features/home/month_sheet.dart:77-90` (`Card`), `:93` (`SpendingCard`).

Fix: drop the `Card` around the figures (keep 0 top: the header gives 16), or make it a `card2` group like the rest; give `SpendingCard` a sheet variant on `card2` (or wrap it in `SheetSurfaceScope`-aware surface).

### R15. Accounts Wallet: loose header, uneven dots, orphan "Archive" (Medium)

Pictures: `route__accounts_light_1x`, `scrollend_accounts_scroll_end_light_1x`.

- "Wallet" glyph bottom to card 17; other headers on the page are 12 visible (8 layout). The pager is `cardH + AppSpace.m` tall with the card centred, adding 6 above and below (`lib/features/accounts/wallet.dart:80-81`).
- Dots: 21 above, 15 below to the detail card.
- Detail card actions wrap: "Move money" and "Edit" on one row, "Archive" alone on a second row (`wallet.dart:314-336`).

Fix: pager height `cardH` with the shadow allowed to paint outside (`clipBehavior: Clip.none` is already set), or subtract the 6 from the header gap; dots with 8 above and 8 below (`_Dot` vertical `AppSpace.s` + the `SizedBox(height: AppSpace.s)` at `:148`, make it one value); actions as a `Row` of three `Expanded` buttons that drop to icon + short label, or move Archive into the card's ••• menu.

### R16. Category sheet: full height with an empty band, ragged grids (Medium)

Pictures: `sheet_category_new_tall`, `sheet_category_edit_tall` (1700 high).

- The sheet always fills the screen: about 600 dp of empty white between the colour swatches and the pinned button. Code: `lib/features/settings/categories_screen.dart:326` (`Expanded(child: PinnedActions(...))`).
- Icon grid: six 48 dp targets with 8 gaps = 328 of 358, so a 30 dp ragged right edge; swatches are a 4 x 2 block on the left half (`:407`, `:441-447`).

Fix: size the sheet to its content (`mainAxisSize: min` + `Flexible`, as the month sheet does), keep it scrollable under the pinned action when tall; spread the icon grid across the width (`spaceBetween` per row, or 7 columns with computed gaps); swatches either 8 in one row (8 x 40 + 7 x 8 = 376 does not fit: keep 4 x 2 but spread to the full width).

### R17. Modal X-bar pages: content 10 under the bar, X at x 10 (Medium)

Pictures: `route__settings_bank-apps`, `route__settings_senders`, `route__settings_rationale_notification`, `route__settings_rationale_sms`.

- First content 10 below the bar (bar glass bottom 53, field top 64). Rule (Sheets / pickers with Done): 16.
- The close X button starts at x 10 (`leadingWidth: 68` centring a 48 button); every other page's top-left control starts at the 16 gutter.

Code: `lib/features/settings/bank_apps_screen.dart:42-44` (leading), `:63` and the loaded list padding (`AppSpace.s` top); `lib/features/settings/sender_allowlist_screen.dart:148`, `:184`; `lib/features/settings/rationale_screen.dart:128`.

Fix: top padding `AppSpace.gutter`; `leadingWidth: AppSpace.gutter + 48 + AppSpace.s` with the button aligned start at 16 (or a shared modal bar widget so the three screens cannot drift).

### R18. Segmented controls: two heights and two selected looks (Low)

- Form controls are 56 (rule), but the in-form segmented controls are 46: category sheet "Kind" and "Counts as" (`sheet_category_*`), review sheet "Spent / Received" (`sheet_txn_review`, `sheet_capture_resolve`), recurring "Day / Week / Month / Year" (`sheet_recurring_*`). The add-entry kind switch is 56.
- In the category sheet, "Counts as" shows the selected segment as a violet-tinted pill with an outline, "Kind" as the raised white thumb.

Code: `lib/shared/segmented_look.dart` (track/thumb), `lib/features/settings/categories_screen.dart` (counts-as segment), `lib/features/review/txn_form.dart`, `lib/features/recurring/recurring_sheet_pickers.dart`.

Fix: one form segmented control at `AppSizes.button` (56) with the raised thumb; the bucket colour can show as a dot inside the selected label instead of a tinted pill. Page-level filters (Trends 6/12 months, Review tabs) can stay 46.

### R19. Keypad keys inset 4 dp from the sheet column (Low)

Pictures: `sheet_add_*`. Keys span x 20 to 369; the entry panel, payee field and pinned button span 16 to 373. Code: `lib/shared/widgets/keypad.dart:61` (`EdgeInsets.all(4)` per key). Fix: drop the per-key `EdgeInsets.all(4)` and space keys with an 8 dp gap between them only (`Row`/`Column` `spacing`), so the outer keys sit on the 16 column.

### R20. Account sheet: duplicate "Bank" label, summary line 4 dp off (Low)

Pictures: `sheet_account_*`.

- "Bank" `FieldHeading` (y 677) and the picker's own floating "Bank" label (y 694) say the same word 17 dp apart. Drop the floating label (or the heading).
- Card summary "₹54,000 owed · ₹96,000 available" at x 32; the helper text above it at x 36. `lib/features/accounts/account_sheet_fields.dart:248` (`EdgeInsets.fromLTRB(AppSpace.gutter, ...)`). Fix: same inset as the helper text (gutter + 4) or move the helper to 32; one value for both.

### R21. Filter and Finish-setup headings off the shared pattern (Low)

- Filter sheets: "Account", "Date", "Category", "Capture log" are `titleSmall` in ink (`lib/features/activity/filter_sheet.dart:169`, `:187`, `:212`, `:231`); the rule is `FieldHeading` (13/500 ink2). "Category" repeats the sheet title on the Category sheet. "Show the capture log" (`:236`) is a bare row with a chevron outside any group.
- Finish setup: "2 of 5 done" at x 16 (`lib/features/home/finish_setup_sheet.dart:76`); group labels are at 32.

Fix: `FieldHeading`; the capture-log row as a one-row `GroupedSection`; Finish setup label as the group's `header`.

### R22. One group, three row styles (Low)

Pictures: `sheet_txn_review`, `sheet_capture_resolve`. In one group: an inline underlined "Paid to" field, plain "Category" / "Date" rows with grey values and chevrons, and a two-line "Account / HDFC Savings" row with an icon. Code: `lib/features/review/txn_form.dart`, `AccountFieldRow` (`lib/features/accounts/account_pick_widgets.dart`). Fix: give "Account" the same one-line title + value + chevron as Category and Date (icon optional for all or none).

### R23. Dock clearance on Plan and Home (Low)

Pictures: `scrollend_*_light_1x`. Dock top at 756.

| Screen | Last content bottom | Gap | Rule |
| --- | --- | --- | --- |
| Accounts | 733 (card) | 22 | 24 (fine) |
| Transactions | 729 ("That's everything") | 27 | 24 (fine) |
| Home | 715 ("Updated just now") | 40 | 24 |
| Plan | 709 (last tile) | 46 | 24 |

Code: `lib/features/plan/plan_screen.dart:234` (`SizedBox(key: planEndKey, height: AppSpace.l)` on top of `tabBarClearance`); Home's status line reserves a 48 dp row for Retry (`lib/features/home/home_screen.dart:246`), which is a deliberate no-shift slot. Fix: Plan, drop the extra 24 (keep the key on a zero-height box for the shift test). Home: leave, or reserve only the line height when not stale.

### R24. Icons that do not grow with text (Low)

Pictures: `route__home_light_2x`, `route__plan_light_2x`, `route__weekly-review_light_2x`, `route__plan_budgets_light_2x`. Rule 11: icons grow with the text up to 1.6x.

- Fixed sizes: Home hero chevron and eye (`lib/features/home/home_hero.dart:294`, `lib/features/home/home_hero_parts.dart:36`, `:202`), Plan hero chevrons (`lib/features/plan/plan_hero.dart:88`, `:122`), `InkLink` chevron (`lib/features/plan/ink_link.dart:28`), the Transactions review banner chevron, the bucket dot (`bucket_header.dart:61`, 10 dp).
- The trend arrow sits beside the second line of a wrapped "₹500 less than last week" (Home hero, Weekly recap hero) instead of the first.

Fix: `scaledIconSize(context, n)`; trend row `crossAxisAlignment: start` with the arrow's top padding matched to the first line.

### R25. Budget ring label collides with the ring at 200% (Low)

Picture: `route__plan_budgets_light_2x`: "₹2,900" and "Left this month" touch the ring stroke. Code: `lib/features/budgets/budget_ring.dart`. Fix: `FittedBox(scaleDown)` inside a box of the ring's inner diameter minus 2 x 12, or grow the ring with text scale.

### R26. Orphan words and lone items (Low)

- Trends legend: "— Received" alone on a second row (`route__plan_trends`, `lib/features/trends/trends_chart.dart:280`). Fix: put the line marker first or let the legend use `spaceBetween` on two balanced rows.
- Keep capture running step 3: "it." alone (`route__settings_battery`). Copy.
- Extra SMS senders: "Accept any bank-style / sender" (`lib/features/settings/sender_allowlist_screen.dart:208`). Copy ("Any bank-style sender").
- Settings at 200%: "Week starts / on". Copy ("First day of week") or accept.

### R27. Weekly recap: "Weekly limit" label over a row named "Weekly limit" (Low)

Picture: `route__weekly-review_light_1x`. Group label "Weekly limit" 37 below the card above, then a row titled "Weekly limit". The page otherwise uses `SectionHeader`s (Top categories, Biggest payments, Daily limit, Budgets close to the limit). Code: `lib/features/weekly_review/weekly_review_screen.dart:130-151`. Fix: a `SectionHeader('Weekly limit')` (32 above) with the row titled "Limit", or no label.

### R28. Recurring sheet: "Repeats every" box 8 above the period switch (Low)

Pictures: `sheet_recurring_new`, `sheet_recurring_edit`. Count box bottom 613 to the Day / Week / Month / Year track 621: 8, against 12 between the other controls. Code: `lib/features/recurring/recurring_sheet.dart:352` (`SizedBox(height: AppSpace.s)`). Fix: `AppSpace.m`.

### R29. Plan Tools tiles: icon tops differ in one row (Low)

Picture: `route__plan_light_1x`. Budgets' icon is centred on its 56 dp ring (icon centre y 872), Bills' icon sits at the tile top (centre y 862), so the two icons in one row are 10 dp apart. Code: `lib/features/plan/plan_screen.dart:500` (`_Tiles`). Fix: top-align the Budgets icon and let the ring sit to its right at the same top, or give every tile a ring-height header row.

## Checked and fine

Section rhythm on Home, Plan, Trends, Weekly recap, Accounts, Settings (32 / 8); Home "Needs you" right under the hero (H7 done) with 44 dp chips at x 32 and text at 88; transaction rows 64 high, chip 44, text +72; settings rows 52 / 64, chip 36, text +64; card inner padding 16 and hero 24 / 24 / 24 / 16 everywhere; sheet header to content 27 to 31 glyph to glyph (16 layout) on every sheet except R13 and R14; pinned actions 16 above and 16 + safe area below; dialogs 24 padding; tablet and split-view pictures keep the content column, the rail and the capsule aligned; dark pictures match light except R14.

## Order to fix

Run group 0 first (alone, it changes shared widgets the others call). Groups A to F touch separate folders and can run in parallel after it. Each group runs the `design-system.md` checklist and updates the doc where a rule changes.

### Group 0: shared and theme (first, one agent)

Files: `lib/shared/large_title_scaffold.dart`, `lib/shared/widgets/rows.dart`, `lib/shared/widgets/keypad.dart`, `lib/shared/dialogs.dart`, `lib/shared/segmented_look.dart`, `apps/mobile/docs/design-system.md`, related tests (no-shift, layout).

- R1 page-top numbers (after the owner picks them), R2 action width reserve.
- R5 `GroupedSection.headerTop` (and the skeleton twin).
- R6 neutral `RowIcon` disc on sheets. R7 switch-row padding with a subtitle; light sheet divider contrast check. R8 the `ListRow` subtitle line cap (if 3 lines is chosen).
- R9 a shared inline-link style (zero horizontal padding, 48 dp height) and the dialog action edge.
- R18 a 56 dp form segmented control. R19 keypad edge.
- Doc: "Page top" (R1, R11 wording), `GroupedSection` first-group rule, inline links.

### Group A: home + plan

Files: `lib/features/home/*`, `lib/features/plan/*`.

- R3 Plan stepper gap (`plan_screen.dart`), R23 Plan end spacer, R29 tool tiles.
- R9 `InkLink` / "Change split" (use the shared link style), R24 hero chevrons, eye, trend arrow (Home and Plan heroes).
- R13 plan setup headings. R14 month sheet. R21 Finish setup label (`finish_setup_sheet.dart`).

### Group B: activity + review

Files: `lib/features/activity/*`, `lib/features/review/*`.

- R4 kind switch layout (`activity_controls.dart`, `activity_header.dart`, `activity_info_line.dart`); R8 info line at 2x.
- R21 filter sheet headings and capture-log row.
- R9 "Confirm all" (`review_screen.dart`).
- R5 call sites in `txn_review_sheet.dart:266` and `capture_resolve_sheet.dart:256`; R12 capture-resolve heading; R22 row styles (`txn_form.dart`); R18 the review sheets' segmented control (adopt group 0's widget).

### Group C: accounts + cards

Files: `lib/features/accounts/*`, `lib/features/credit_cards/*`.

- R15 Wallet pager, dots, actions.
- R8 "Last 4 digits" helper (`account_sheet.dart:499`), R20 duplicate Bank label and summary inset (`account_sheet_fields.dart`), R22 `AccountFieldRow` look (coordinate with group B: B uses it, C owns the file; do it in C).

### Group D: settings + notifications

Files: `lib/features/settings/*`, `lib/features/notifications/*`.

- R5 first-group `headerTop: 0` (Notifications settings, Categories) and the extra spacers in `categories_screen.dart`.
- R8 "Budget near its limit" copy, Check capture actions with `valueBelow`.
- R16 category sheet size and grids, R18 category segmented controls.
- R17 modal X-bar pages (Bank apps, Extra SMS senders, rationale).
- R26 copy: battery step 3, senders switch title, "Week starts on".

### Group E: budgets + bills + weekly recap + trends

Files: `lib/features/budgets/*`, `lib/features/recurring/*`, `lib/features/weekly_review/*`, `lib/features/trends/*`.

- R3 Budgets stepper gap, R10 bucket headers, R25 ring label at 2x, R24 bucket dot.
- R7 re-check `budget_sheet.dart` after group 0.
- R11 Bills first header (`recurring_screen.dart`), R28 recurring sheet gap, R18 recurring segmented control.
- R27 Weekly limit label, R24 weekly trend arrow.
- R26 Trends legend.

### Group F: auth + onboarding + update

Files: `lib/features/auth/*`, `lib/features/onboarding/*`, `lib/features/update/*`.

- R9 "Forgot password?" and "Skip" edges (adopt the shared link style).
- Nothing else measured off; the update sheet and reauth sheets meet the sheet rules.
