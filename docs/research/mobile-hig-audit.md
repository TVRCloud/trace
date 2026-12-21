# Android app HIG audit (apple-design skill)

Date: 2026-12-18. Scope: every route and sheet of `apps/mobile`, from the pictures in
`apps/mobile/build/shots/audit/` (rendered 18:00 the day before; 390 dp wide, 1 px = 1 dp at 1x). Light 1x for all
27 routes and 43 sheets; dark 1x for Home, Plan, Transactions, Accounts, Trends, Budgets, Weekly recap, Review and the
budget, receipt and capture sheets; light 2x for Home, Plan, Transactions, Accounts, Settings, Review and the New entry
sheets. Code read: `lib/theme/tokens.dart`, `app_theme.dart`, `lib/shared/**`, and the feature files cited below. Read-only
audit: no code changed, nothing re-rendered.

Method: the apple-design skill's review process (context, references, five lenses, report). References opened:
`accessibility.md`, `layout.md`, `typography.md`, `color.md`, `designing-for-ios.md`, `cross-platform.md`, `modality.md`,
`sheets.md`, `alerts.md`, `feedback.md`, `loading.md`, `writing.md`, `charting-data.md`, `charts.md`,
`entering-data.md`, `lists-and-tables.md`, `settings.md`, `onboarding.md`, `motion.md`, `playing-haptics.md`,
`tab-bars.md`, `branding.md`, `dark-mode.md`, `icons.md`.

Contrast is computed from the hex values in `tokens.dart` (WCAG formula), or sampled from the PNGs where a colour is
built at runtime (marked "sampled"). PNGs are lossless, so samples are exact pixels, but a 1 px anti-aliased edge can
read a little lighter than the colour that drew it.

Not re-reported (done or planned elsewhere): everything in `mobile-design-audit.md` groups 1 to 3, and the spacing audit's
groups 4 to 6 (sheet header layouts, pinned action spacing, trailing parts at 2x, mid-word breaks, dock clearance,
switch-off track, swatch orphan, Plan tile chip, Trends right edge, stacked See all). Open items from the first audit
(L1 to L5, P6, P7, P9, W1) are re-confirmed in one place at the end of Improvements.

## Summary

Rating: **Needs work** (no Critical, 6 High, 14 Medium, 6 Low).

The thesis is clear and mostly kept: a calm graphite money app where one hero card per screen says the number that
matters, and the rest stays quiet. What it will be remembered by is the hero figure on its solid card with the day bars
beneath it, the floating glass dock, and the wallet of real-looking cards. The token layer is in good shape: every text
token passes 4.5:1 in both themes (lowest: `ink3` on `card2`, 4.58 light and 4.56 dark).

What holds it back is not the tokens but how features spend them. The ember accent, meant for "today and the one primary
action", also means Wants, "more than usual", "owed on a card", the Review count and the selected card network. Green
means income, "spent less", "under budget", "saved", "verified" and "check passed". Several money words change name
inside one flow (Spent, Paid, expense, Debit). And a few accessibility details slipped through the tests because they
are built outside the tokens: a warning glyph at 2.2:1, sign-in fields at 1.6:1, and haptics that ignore Android's
touch-feedback setting.

Top problems:

1. One colour, many meanings: ember and green each carry five or more meanings (H1, H2).
2. A credit card's utilisation band is told by colour alone, in two near-identical oranges (H3).
3. Haptics play even when the person has turned touch vibration off (H4).
4. The amber warning glyph is 2.20:1 on white (H5); sign-in field edges are 1.6:1 (H6).
5. Home puts "Needs you" last, below the fold, under a copy of the Transactions list (H7).

## Critical

None. Nothing found blocks use outright: every failure below has a text or label beside it that still carries the
meaning, which is why they are High rather than Critical.

## Improvements

### H1. The ember accent means six things (High)

**What.** The design system says ember (`hero` #D9773A light / #E58A4B dark, `link` as text) "means only today and the
one primary action per screen" (`docs/design-system.md`, Money screens). On screen it also means:

| Meaning | Where (picture) | Code |
| --- | --- | --- |
| Today | Home hero day bar (`route__home_*`) | `home_hero_parts.dart` |
| The Wants bucket | Plan split bar, Trends stacked bar and legend (`route__plan_*`, `route__plan_trends_*`) | `plan/plan_look.dart:12` `Bucket.want => c.hero` |
| "More than usual" (read as such) | Trends By category: Food's dot is ember, Rent and Groceries black | `trends/category_table.dart:129` (bucket colour, unlabelled) |
| Owed on a card | Credit cards ring at 36% (`route__accounts_cards_*`) | `credit_cards/credit_cards_screen.dart:118`, `card_detail_screen.dart:290` |
| A count | Transactions "5 payments to review" disc, ember on 18% ember | `activity/activity_widgets.dart:39-46` |
| Selected / unread | Account sheet "Visa" card chip; notification unread dots | account sheet fields, `notifications_screen.dart` |

The same count is ink in the dock badge and ember on the Transactions card, one screen apart.

**Why.** `color.md › Best practices`: "Avoid using the same color to mean different things." `branding.md › Best
practices`: "Minimize its use on controls and instead use it intentionally for primary actions or status indicators."

**Fix.**
- Review count: ink badge, as the design system already says. `activity_widgets.dart:39` fill `c.card2`, `:46` text `c.ink`.
- Credit cards ring: `c.ink` while owed, `c.amber` only when due within five days (the existing `dueTone` rule), never `c.hero`.
- Wants: give the bucket its own data token instead of the accent. Option A (recommended): a muted slate-violet
  `want` role, #6C63C9 light (4.92:1 on `card`, 4.08 on `card2`) and #A59CF5 dark (7.02 on `card`, 5.98 on `card2`),
  distinct from ink, green and `ink3`. Option B, if no new hue is wanted: Wants in `ink2` with a 45° hatch in the
  painter. Either way `bucketColor` in `plan_look.dart:10-15` is the single switch; Trends and Plan follow.
- Trends By category: the dot is the bucket, so say it. Add the bucket word to the subtitle ("Wants · ₹1,800 more than
  usual") or drop the dot.
- Selected network chip: selected state in ink (thumb or 2 px ink outline), like every other picker.

### H2. Green means income and also "good" (Medium)

**What.** `income` green (#12723F / #3DD68C) is the money-in colour, with the `+` sign. It also paints:
- Weekly recap "₹300 less than the week before" as green text (`weekly_review_screen.dart:439`), while Home writes the
  same idea in ink with a small green arrow.
- Budgets under 80%: the Budgets ring, the bars and "24% used" (`budgets/budget_look.dart:12`).
- Plan "Saved" bucket (`plan_look.dart:13`), credit utilisation under 30% (`credit_cards/due_labels.dart:35`), a card
  with nothing owed, Check capture's passed rows, the verified email tick.

So a green figure on the Weekly recap reads as money in, and a green ring on Budgets reads as income, when both mean
"fine".

**Why.** `color.md › Best practices` (quoted in H1). `color.md › Inclusive color`: "Avoid relying solely on color to
differentiate between objects, indicate interactivity, or communicate essential information."

**Fix.** Keep green for money direction (`+` amounts, Saved, which is money kept). "Fine" status becomes ink plus the
check icon the budget rows already have; the Budgets ring at "ok" uses `c.ink` (amber and red stay for near and over).
Weekly recap's comparison line: ink text with the trend arrow, like Home (`weekly_review_screen.dart:439`).

### H3. Credit-card utilisation is told by colour alone (High)

**What.** `route__accounts_cards_light_1x`: the Axis Magnus bar at 36% is amber, which by `utilTone`
(`credit_cards/due_labels.dart:33-38`) means "worth a look" (30 to 70%). The words under it say only "36% of ₹1,50,000
used · ₹96,000 available": the judgement is in the colour. Above it, the summary ring for the same cards is ember
(`hero`, "owed"). Ember #D9773A and amber #B86E00 sit 140 dp apart with different meanings; the two differ by about 1.2:1
in luminance.

**Why.** `accessibility.md › Vision`: "Convey information with more than color alone." `color.md › Best practices`
(H1).

**Fix.** Write the band beside the figure: "36% used · worth a look" (and "high", "fine"), with the warning icon from
`StatusPill` for the high band. Ring follows H1 (ink, amber only when due soon). Put the words in `due_labels.dart` next to
`utilTone` so the web's bands and the words stay together.

### H4. Haptics ignore the system's touch-feedback setting (High)

**What.** `android/app/src/main/kotlin/com/trace/app/HapticsChannel.kt:35-39` plays every effect straight through
`Vibrator.vibrate(effect)`, with no usage attribute and no check of the system setting. Android's "Vibration & haptics >
Touch feedback" off therefore does not silence the app's ticks (dock scrub, segment glide, day-bar scrub, confirm,
warn). The class comment says this is on purpose: view haptics are "switched off or softened on many phones". There is no
in-app switch either.

**Why.** `playing-haptics.md › Best practices`: "Make haptics optional." and "Let people turn off or mute haptics."
`playing-haptics.md › Best practices`: "Avoid overusing haptics."

**Fix.** Respect the person's choice and keep the strength where it is allowed:
- API 33+: `v.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_TOUCH))`, so the system's
  touch-feedback setting applies.
- Below 33: read `Settings.System.getInt(context.contentResolver, Settings.System.HAPTIC_FEEDBACK_ENABLED, 1)` and
  return `true` without vibrating when it is 0 (so Dart does not fall back to Flutter's haptics).
- Optional: a "Vibration" switch in Settings > Appearance if owners report the system switch is too coarse.

Not verifiable from pictures: how strong each effect feels on a device.

### H5. The amber warning glyph is 2.20:1 on white (High)

**What.** Status glyphs that mean "needs attention" use the raw iOS hue `RowColors.amber` #FF9500. On white (`card`) it is
**2.20:1**, on `card2` 1.83:1. Sampled in `route__settings_check_light_1x`: the "!" before "Check again" and "Open
Settings" is exactly #FF9500. Code: `shared/widgets/rows.dart:376` and `:412` (ListRow warning icon),
`settings/verify_email_row.dart:237`, `settings/check_capture_screen.dart:186`. In dark it is fine (7.73:1 on `card`).

**Why.** `accessibility.md › Vision`: "it's important that there's enough contrast between foreground text and icons and
background colors." WCAG 1.4.11 asks 3:1 for a graphic that carries meaning. The project's own rule 9 tests tokens, but
`RowColors` sits outside the test.

**Fix.** Use the tested token for the glyph: `c.amberText` (#935800, 5.77:1 on `card`, 4.79 on `card2`; dark #FFB547,
9.68). Replace `RowColors.amber` in those four places, and add `RowColors.amber`-as-glyph to `test/contrast_test.dart`'s
forbidden list so it cannot return. The tinted disc (`RowIcon.tinted`) already draws a darker glyph (#BC7005 sampled,
about 3.4:1 on its tint) and can stay.

### H6. Sign-in and sign-up fields are 1.6:1 against the backdrop (High)

**What.** On the always-dark auth backdrop the field edge is `glassBorder` (white at 10%) on `card`
(`features/auth/auth_widgets.dart:99`). Sampled in `route__sign-in_light_1x`: edge #46464A against the backdrop #27272A,
**1.59:1**; at the top edge, where the ember glow sits behind it, 1.17:1. The field fill #1C1C1F against the backdrop is
1.16:1. The labels ("Email", "Password") and placeholders still identify the fields, so this is High, not Critical.

**Why.** Rule 4a of `docs/design-system.md` (field outline at least 3:1, WCAG 1.4.11). `accessibility.md › Vision`
(contrast for "text and icons and background colors"). `dark-mode.md › Dark Mode colors`: "Aim for sufficient color
contrast in all appearances."

**Fix.** Use `c.fieldBorder` for the dark look too (#77777D: 3.82:1 on `card`, 4.27 on `bg`). Keep the ember focus ring.
One line: `(dark ? c.glassBorder : c.fieldBorder)` becomes `c.fieldBorder`. Check the sign-up step bar's empty
segments at the same time (they read as about 1.3:1 on the backdrop; the step is also spoken, so Low).

### H7. Home buries "Needs you" below the fold (High)

**What.** `route__home_light_1x`: the order is hero, Accounts strip, Latest transactions, Needs you. "Needs you" (5
payments to review, Netflix due tomorrow, Finish setup) starts at y ≈ 848 on a phone whose screen is about 844 tall, so
on most phones it is off screen at launch. Latest transactions above it repeats the top of the Transactions tab. On the
two-column layout the same block sits beside the hero, so the wide layout already has the better order.
Code: `features/home/home_screen.dart:179` `[hero, ...strip, ...recent, ?needs]`.

**Why.** `layout.md › Visual hierarchy`: "Order content by relative importance." `designing-for-ios.md › Best practices`:
help people "concentrate on primary tasks".

**Fix.** `[hero, ?needs, ...strip, ...recent]` at `home_screen.dart:179`, matching the two-column order at `:169`. Needs
you is already hidden when empty, so a calm month still opens on the hero and the cards.

### H8. Money words change name inside one flow (Medium)

**What.**
- New entry: the segments say **Spent / Received / Moved**; the buttons say **Add expense / Add income / Move money**
  (`activity/add_transaction_sheet.dart:309`). Rows then say **Paid** and **Received**; Trends says **Came in**.
- Review payment and Couldn't match: **Debit / Credit** (`review/txn_form.dart:336`, `activity/txn_sheet_parts.dart:103`,
  `activity/ledger_row.dart:64`, `core/money.dart:87`) and **Merchant** (`txn_form.dart:350`), where New entry says
  **Paid to?** and Trends says **Top payees**.
- Plan tile and page: **Bills**; its sheets: **New recurring / Edit recurring** (`recurring/recurring_sheet.dart:213`); and
  Salary lives under Bills.
- "Send 2 waiting **saves** to this account?" (`sheet_dialog_send_saves`): "saves" is the system's word for queued writes.

**Why.** `writing.md › Best practices`: "Build language patterns." and "Consistency builds familiarity". The skill's
content lens: an action keeps its name through the whole flow. `writing.md › Getting started`: "Write for everyone"
(no jargon; Debit/Credit flip meaning between a bank statement and a card statement).

**Fix.** One table, applied everywhere: Spent (rows "Spent · HDFC"), Received, Moved; buttons "Add spending", "Add money
in", "Move money"; Debit/Credit replaced by the same Spent/Received segment; Merchant becomes "Paid to" (and "From" for
money in); the payee list "Top places you paid". Pick Bills or Recurring once (Recurring fits Salary; or keep Bills and
title the sheets "New bill" / "Edit bill"). Dialog: "Send 2 entries that are waiting to this account?".

### H9. A reversible archive asks first (Medium)

**What.** Archiving an account opens `confirmDestructive` "Archive HDFC Savings?" whose own body says "you can bring it
back from the Archived section" (`accounts/account_sheet_save.dart:165-171`). Budgets, bills and transactions already
act at once and offer Undo.

**Why.** `alerts.md › Best practices`: "Avoid displaying alerts for common, undoable actions, even when they're
destructive." `feedback.md › Best practices`: warn only for data loss that is "unexpected and irreversible". It also
breaks rule 10 of the design system.

**Fix.** Archive at once, then the Undo snackbar (call `restore`), as `budget_sheet.dart:392-407` does for a budget.
Delete stays confirmed (it is irreversible).

### H10. Review's Undo disappears after 8 seconds (Medium)

**What.** Confirm and remove in Review show "Confirmed Swiggy · Undo" with `persist: false` and an 8 s window; closing
the snackbar is what sends the change (`review/review_screen.dart:44`, `:110`). Same in Extra SMS senders
(`settings/sender_allowlist_screen.dart:83`). Every other Undo in the app persists (Flutter's default when a snackbar has
an action). With TalkBack, reaching the Undo button in 8 s after a swipe is hard.

**Why.** `accessibility.md › Cognitive`: "Minimize use of time-boxed interface elements." and "Prefer dismissing views
with an explicit action."

**Fix.** When `MediaQuery.accessibleNavigationOf(context)` is true, keep `persist: true` and send on the next route change
or the next action; otherwise a longer window (about 15 s). The commit-on-close logic stays.

### H11. Check capture names the goal, not the result (Medium)

**What.** `route__settings_check_light_1x`: a failed row keeps the passing title. "Server reachable" sits over
"Couldn't reach money.example.com"; "Capture is on and allowed" sits over "Bank SMS and app notifications are both off".
Read top to bottom, the titles say everything is fine. The actions come in three looks: amber "Check again" with an icon,
amber "Open Settings", grey "Fix" (reads as disabled), and "Check again" appears twice (row and bottom bar). The
explanations are cut at two lines ("Captures wait on the phone and send l…", "which delays u…").
Code: `settings/check_capture_screen.dart:69-94`, `:234`.

**Why.** `writing.md › Best practices`: "Write clear error messages" and "be clear about what someone can do to fix it".
`writing.md › Best practices`: "Consider each screen's purpose … put the most important information first."

**Fix.** Title states the result when a check fails ("Can't reach the server", "Capture is off", "Android may pause
capture"); passed rows keep the affirmative. One action style (link colour with a chevron, `c.link`), no row "Check
again" while the bar has one. Let the explanation wrap (no `maxLines` on status rows).

### H12. One category, three looks (Medium)

**What.** Food is an orange fork on an orange tint in Budgets, the month sheet and the budget sheet; a grey tag in
Transactions, Home, Weekly recap, Bills, the entry sheets, filters and Settings > Categories; and an ember dot (its
bucket) in Trends. The month sheet's bar is indigo, orange, purple (category colours); Trends' bar for the same month is
ink, ember, green (bucket colours).

**Why.** `charting-data.md › Best practices`: "use one chart type and consistent colors, annotations, layouts, and
descriptive text to signal that the dataset remains the same." This extends P9 (same glyph everywhere) with the colour
split.

**Fix.** One `CategoryTile.of(category)` with the category's own glyph and colour in every row and picker (it already
exists, `shared/widgets/tiles.dart:52`); the entry sheets' category picker and `TxnRow` callers pass the category instead
of a bare tag. Charts that show buckets say "Needs / Wants / Saved" in their legend (Trends does) and never reuse category
colours for buckets.

### H13. Three selected looks for segmented controls (Medium)

**What.** White thumb on grey track (Trends, Review, Day/Week/Month, filters, Debit/Credit); grey filled thumb (Spent /
Received / Moved on the recurring sheets, "Counts as" Need with a 1.5 px border on the category sheet); and a tinted thumb
(pink Spent, green Received on New entry). On `sheet_recurring_edit` two of these sit 450 dp apart on one sheet. The first
audit's P7 listed two styles; there are now three.

**Why.** `writing.md › Best practices`: "Build language patterns" holds for controls too (judgment: one control, one look).
`color.md › Best practices` (H1: the kind tint makes red and green mean "selected").

**Fix.** Every single-choice control draws the `SegmentedPills` look over `GlideSegments`. The kind colour, if kept, goes
on the amount only (it already turns red/green there).

### H14. The same thing said twice on one screen (Medium)

**What.**
- Settings: the profile card and the "You" group both show "Amegh / a@example.com" (`route__settings_light_1x`).
- Settings: one failed load shows twice, a banner "Couldn't load your preferences…" plus a row "Couldn't load your
  settings. Tap to try again" (`settings/preference_rows.dart:66`, `settings/settings_screen.dart:208`).
- Plan's split card: a sliders icon labelled "Change split" and a "Change split" link in the same card
  (`plan/split_card.dart:67` and `:103`).
- Card detail: ₹4,500 in the card art and again as the hero figure (`route__accounts_cards_acc2_light_1x`).
- Budgets: the hero's "₹9,100 spent of ₹12,000" repeats as the "Not sorted" group caption 50 dp below.

**Why.** `designing-for-ios.md › Best practices`: "limiting the number of onscreen controls". The design principle of
Simplicity: has every element earned its place? `layout.md › Visual hierarchy`: progressive disclosure.

**Fix.** Drop the "You" group's Name and Email rows into the profile card (tap the card to edit), or drop the card. One
error per failure: keep the `InlineError` banner, make the row plain while it shows. Remove the sliders `IconButton` at
`split_card.dart:67`. On card detail, hide the money line on the card art (`AccountCard(showBalance: false)` or similar).
Budgets: the group caption says what is different (its own count, "3 budgets").

### H15. Two ways out that mean different things (Medium)

**What.**
- Update sheet: "Done" in the header and "Not now" under the button; while downloading, "Done" and "Cancel". Does Done
  cancel the download? (`update/update_sheet.dart:76`).
- Finish setup: "Close" and "Hide" side by side (`home/finish_setup_sheet.dart:66-68`); the difference (for now vs for
  good) is not written.
- Filters: the leading slot, where every other sheet has Cancel, holds "Reset", which clears instead of leaving
  (`activity/filter_sheet.dart:148`).

This is about what the buttons mean, not where they sit (the header layout itself is in spacing group 4).

**Why.** `modality.md › Best practices`: "Always give people an obvious way to dismiss a modal view." `sheets.md › Best
practices`: "Provide an alternative to the Done button" (a Cancel that does not confirm).

**Fix.** Update: no header Done; one "Not now" (idle) or "Cancel download" (downloading). Finish setup: "Close" only, and
a "Don't show this again" row at the end of the list. Filters: leading "Cancel", "Reset" as a text button at the end of
the body (or beside Apply when something is set).

### H16. Primary buttons that allow an empty form (Medium)

**What.** New budget's "Add budget" is black and enabled with no category and ₹0 (`sheet_budget_new`); New recurring's
"Add" is enabled at ₹0 with no payee (`sheet_recurring_new`). The account, entry, card-payment and delete-account sheets
disable their button until the form is valid, and Couldn't match says why ("Choose the account you paid from.").
Not verified: what tapping the enabled button does (it may show an error).

**Why.** `entering-data.md › Best practices`: "Make the button available only after people enter the data you require."
and "Dynamically validate field values."

**Fix.** Same rule as the other sheets: disabled until valid, with one helper line above it saying what is missing
("Choose a category", "Enter an amount"). `budgets/budget_sheet.dart` and `recurring/recurring_sheet.dart` pinned
actions.

### H17. In dark, groups on a sheet disappear (Medium)

**What.** Sampled in `sheet_budget_edit_dark_1x` and `sheet_receipt_spent_dark_1x`: the sheet is #1C1C1F and the groups
on it are also #1C1C1F, with an edge of #222225 (1.05:1). The only exception on the same sheet is the "Warn me" group,
sunk to #101011. So one sheet has two group treatments and neither reads as a group. The first audit's P3 fixed light
(`card2` on sheets); dark was left as is.

**Why.** `layout.md › Visual hierarchy`: "Group related items to clearly express related information or functions."
`dark-mode.md › Platform considerations` (elevated surfaces in modals).

**Fix.** `SheetSurfaceScope` in dark gives groups `card2` #29292D (1.17:1 against `card`, the same step light uses) with
the `line` hairline; the sunken "Warn me" box uses the same group surface (`budgets/budget_sheet.dart`).

### H18. Trends' past months are 1.4:1 shades (Medium)

**What.** `route__plan_trends_light_1x`, sampled: past months stack three greys, #DBDBDC (1.40:1 on the white card),
#C6C6C9 (1.22:1 against the grey above it) and #8E8E93. Only the selected month shows its colours; the hint says "Colours
show the selected month". To read June's split you must tap June.

**Why.** `charts.md › Best practices`: "don't require interaction to reveal critical information." WCAG 1.4.11 (3:1 for
chart marks). `charting-data.md › Best practices`: "Keep a chart simple, letting people choose when they want additional
details."

**Fix.** Past months as one total bar in `heroBar`/#8E8E93 (3.26:1 on white; dark #6E6E74, 3.36 on `card`), no stack;
only the selected month stacks. The legend and the "Colours show…" line can then go. `trends/trends_chart.dart` painter.

### H19. Two icon families (Medium)

**What.** `lib/` has about 410 Material `Icons.*` references and 137 `LucideIcons.*`. Settings rows, category glyphs,
status icons and the dock are filled Material; the top bar, Plan tiles, rationale lists and sheet fields are Lucide
outline. In `route__settings_light_1x` filled shield and fingerprint sit in the same list as outline "Check for updates".
The design system already says "use `LucideIcons` for new icons".

**Why.** `icons.md › Best practices`: "all interface icons in your app need to use a consistent size, level of detail,
stroke thickness (or weight), and perspective."

**Fix.** Move `lib/shared/**` and the Settings rows to Lucide first (biggest visible surface), then categories
(`core/category_style.dart`). Keep one stroke weight that matches Inter 500.

### H20. Amount colour and sign differ by screen (Medium)

**What.** A spend is "−₹124.55" in red in Transactions and Home; "−₹250.00" in ink on its receipt; "₹600" in grey with no
sign in Weekly recap's Biggest payments; "₹800" in ink in Top categories. Budget and limit fields show "₹5000" with no
grouping while the line under them says "₹4,000.00 of ₹5,000.00" (`sheet_budget_edit`, `sheet_spend_limit`).

**Why.** `color.md › Best practices` (H1) and `writing.md › Best practices` ("Build language patterns"). Extends the first
audit's T4 (format) to colour and sign.

**Fix.** One rule, in `AmountText`: a single transaction always carries its sign and direction colour; totals and
category sums are ink without a sign. Weekly recap's biggest payment uses `AmountText(money:)` like any row. The hero amount
field groups digits as they are typed (`HeroAmountField` in `shared/sheet_kit.dart`).

### Low

- **H21. Plan ring label can drop under 12 sp.** The Budgets tile's "75%" is 12 sp in a 48 dp ring inside a `FittedBox`
  that scales down (`plan/plan_screen.dart:246-252`); "100%" would shrink below the 12 sp floor. Fix: ring 56, or drop
  the `FittedBox` and write the share under the figure. `typography.md › Ensuring legibility`.
- **H22. Add buttons drawn two ways.** Budgets and Bills have the labelled "+ Add" pill; Accounts and Categories a bare
  "+" circle (TalkBack labels exist). Use `TopBarAction` everywhere. Judgment (consistency), per the design system's `TopBarAction` rule.
- **H23. Sign out has no icon.** In `route__settings_light_1x` its text starts at x = 28 while every row above starts at
  x = 80, and the divider above it runs full width (`settings/settings_screen.dart:380`). Give it `RowIcon(LucideIcons.logOut)`.
- **H24. A menu for one action.** Each notification's ••• opens a menu whose only item is Delete
  (`sheet_notifications_menu`). Make it a swipe with a `CustomSemanticsAction`, or add "Mark as read" so the menu earns
  its tap. `lists-and-tables.md › Best practices`.
- **H25. Heading repeats its sentence.** Weekly recap: "Days over your daily limit" over "2 days went over your daily
  limit." Heading "Daily limit", line "Over on 2 days". `writing.md › Getting started` ("Be clear").
- **H26. App-specific theme switch.** Settings > Theme (Match system / Light / Dark). `dark-mode.md › Best practices`:
  "Avoid offering an app-specific appearance setting." On Android this switch is common and the default is right; keep
  "Match system" as default and consider moving the switch lower. Platform choice, not a defect.

### Open items from the first audit, re-confirmed

- **L1 / P1 (High, still visible):** at 2x the hero's trend arrow is about 8 dp next to 26 sp text, chevrons and the eye
  stay 1x, account card names truncate ("HDFC Savi…"). `CategoryTile` does not call `scaledIconSize`
  (`shared/widgets/tiles.dart:72`, `size * 0.5`), so transaction row chips stay 44 dp at 2x. `typography.md › Supporting
  Dynamic Type`: "Increase the size of meaningful interface icons as font size increases."
- **L2:** Plan's month stepper is bare chevrons; Budgets and Weekly recap use round buttons.
- **L3:** "Notifications" group still holds one "Notifications" row; "Bank messages" and "Categories" are one-row groups.
- **L4:** "All Spent Income Moved" still about 4 dp between labels at 1x.
- **L5:** Accounts still lists accounts, then the card wallet under a second "Accounts" heading.
- **P6:** "Due day not set" pill, "Limit: Add the limit on the account", "Bank: Not listed".
- **P7:** dates in three forms ("18/11/2026" on Notifications, "1 Nov – 28 Nov" on Trends, "2 Nov to 8 Nov" on Weekly
  recap); the reauth password field still lacks the show/hide eye that sign-in has; segmented controls now three looks (H13).
- **P9:** dock tabs icon-only; one tag glyph for every category (see H12); wallet glyph for every account in the month sheet.
- **W1:** done (2026-12-21, Android in wave 3, web and Android together after): "this time last week" on both, no "Rough:" prefix ("Not counted yet: 4 payments (₹3,450) waiting in Review", the amber dot and "Estimate." carry it), "Received so far", "From a notification" (Android only; the web never had the old chip text).

## Craft notes

- **C1. The glow came back on the rings (Medium).** `ProgressRing` draws a blurred copy of the arc
  (`MaskFilter.blur`, `shared/premium.dart`, `_RingPainter.paint`) and a sweep from 55% alpha; on Budgets the ring glows
  green in both themes. Ticket #55 and the design system say "No glow or grain". Drop the blur pass and the gradient: a
  flat arc, like `GlowBar` already is. `branding.md › Best practices`: "Ensure branding always defers to content."
- **C2. Saturated iOS hues still reach chrome (Medium).** The SMS rationale tile is #34C759 with a white glyph (2.22:1),
  the notification rationale tile indigo; the New account preview defaults to a bright system-blue card although
  `AppGradients` says "No default blue" (the first swatch in `accounts/account_style.dart:15` is Blue); credit-card rows
  get a purple tint; `RowColors.*` still has 157 uses outside the theme. Rationale tiles: `card2` disc with an ink glyph.
  New account: default to the type's `AppGradients.account` metal until a colour is picked, and show the picked colour
  on the preview (today the swatch is purple while the card art is teal, `sheet_account_edit_card`).
- **C3. Plan's split card spends four actions in one card (Low).** "Sort these", "Change split", "Edit budgets" and the
  sliders icon, plus a paragraph. After H14 there are three links; consider making "Edit budgets" the Budgets tile's job
  (it is directly below) and keeping one link.
- **C4. Point of view.** Strong. The hero card with the Bricolage figure and day bars is the signature and it is spent
  once per screen. The craft question is restraint elsewhere: H1, H2 and C1 are all the same habit, colour reaching for
  emphasis where weight and words already do it. Remove one accessory: the ember on everything but today and the one
  primary action.

## What works (keep)

- **Tokens.** All text roles pass in both themes (`ink2` 7.5 to 9.6, `ink3` 4.56 to 5.99, `link` 5.18 to 9.52, `income`
  and `expense` 4.60 to 10.14); `fieldBorder` 3.26 to 4.27; `amberText` exists for words. The contrast tests are the
  reason, and should be extended to `RowColors` (H5) and the auth look (H6).
- **Loading and errors.** Skeletons shaped like content (`sheet_plan_setup`), `AsyncView`'s timing, "Updated just now"
  at the foot of Home, cause-specific error copy with one "Retry".
- **Honest destructive flows.** Delete account asks for the password and "DELETE" and says "cannot be undone"; transaction
  and budget deletes act at once with Undo; the receipt menu shows Delete disabled with the reason ("You're offline.
  Delete waits for a connection.").
- **Explaining the number.** "How this is worked out" lays out the left-to-spend sum line by line; the Plan hero says
  what the figure is ("About ₹993 a day for 12 days").
- **Permissions in context.** Each rationale screen says what is read, what is dropped and what happens next ("Next,
  Android asks whether to allow SMS access."), before the system prompt.
- **Status never by colour alone on budgets.** "133% used" with an alert icon, "86% used" with a triangle, "24% used"
  with a check.
- **TalkBack.** Swipe rows have custom actions (Review, senders, wallet archive); `RoundIconButton` requires a tooltip;
  section links keep a 48 dp target outside the layout (`TapTargetLink`); the sign-up steps are spoken ("Step 1 of 3").
- **Reach.** Primary actions sit at the bottom of sheets and pushed pages; New entry is the dock's round button.
- **Determinate progress** on the update download ("Downloading… 40%").

## Platform notes

- **Scope.** Android only, Flutter. The principles and foundations (accessibility, colour, type, layout, writing, motion,
  feedback, modality, lists, sheets, forms, charts, settings, onboarding) were applied in full. Apple platform
  conventions were applied only where the project chose them ("Apple craft with a CRED-like finish"): large titles that
  hand over to a compact bar, inset grouped lists, the floating glass tab capsule, sheets with a grabber and
  Cancel / title / action, round back button, continuous corners. Those are judged against Apple's intent; everything
  else follows Android (48 dp targets, sentence case, system back).
- **Haptics** (H4) are Android-specific: the fix is `VibrationAttributes` and the system setting, not Apple's haptic
  patterns.
- **Capitalisation** is sentence case throughout, consistently: right for Material and consistent on every screen.
- **Theme switch** (H26): Apple advises against it; Android apps commonly offer it. Keep, default to Match system.
- **Always-dark sign-in** is a deliberate brand moment (`dark-mode.md › Best practices` allows a dark-only interface "in
  rare cases"); it then has to meet the same contrast floor (H6).

## What I could not verify

- **Motion:** pictures are stills. Not checked: entrance timing, the dock collapse, figure count-up, "remove animations"
  behaviour, whether motion can be interrupted.
- **Haptics:** strength and frequency on a device; only the code path was read.
- **TalkBack order and wording** beyond what the code shows (no device run); dock tab labels when spoken.
- **Contrast of runtime-built colours** comes from PNG samples (exact pixels, but 1 px edges anti-alias lighter).
- **Behaviour of enabled empty-form buttons** (H16) and whether selected category colours show in the category sheet
  (no swatch is ringed in `sheet_category_edit`; the fixture category may have no colour).

### Fixture gaps found

- Counts disagree across pictures: Home and the dock say 5 to review, Plan says 4 waiting, Review shows 2 + 3.
- The month sheet shows Income / Spent / Net ₹0 above "Spent this month ₹26,741".
- Budget sheets say "November 2026" while Budgets shows December 2026; Settings shows "version 1.10.0+70".
- `tool/shots/audit_shots_test.dart:341` renders a "Delete this transaction?" dialog the app no longer shows (deletes
  act at once with Undo; `test/manual_transaction_test.dart:781` checks that). Remove it so the next audit doesn't flag it.
- Route canvases are 2400 tall, so the welcome and sign-in pictures show large empty bands that a phone would not; the
  welcome tour is captured mid-animation (the Swiggy row half faded).
- No pictures of an empty Home, offline Home, or first run after sign-up.

## Order to fix

Waves are scoped by folder so parallel agents do not collide. Shared and theme go first because the others read from them.

**Wave 1 (alone, first): `lib/theme/`, `lib/shared/`, `android/.../HapticsChannel.kt`, `test/contrast_test.dart`**
- H4 haptics respect the system setting.
- H5 warning glyph to `amberText` in `shared/widgets/rows.dart`; add the `RowColors`-as-glyph test.
- H1 token side: add the `want` role (or decide Option B) to `tokens.dart` and its contrast test.
- H17 `SheetSurfaceScope` dark group surface.
- H13 one segmented look (`shared/widgets/pills.dart`, `glide_pill.dart`).
- H20 amount rule in `AmountText`; digit grouping in `HeroAmountField`.
- C1 flat `ProgressRing`; L1/P1 `CategoryTile` scaling.
- H19 Lucide in `lib/shared/**`.

**Wave 2 (in parallel, after wave 1):**
- **home + plan** (`features/home/`, `features/plan/`): H7 order, H1 `bucketColor` to `want`, H14 split card icon,
  H15 Finish setup, C3, H21 ring label, L2 stepper.
- **activity + review** (`features/activity/`, `features/review/`): H1 review count to ink, H8 Debit/Credit,
  Merchant and button labels, H10 Undo window, H15 filter Reset.
- **accounts + cards** (`features/accounts/`, `features/credit_cards/`): H3 utilisation words, H1 ring tone, H9 archive
  with Undo, H14 card-detail duplicate, C2 default card colour and preview, H22 "+ Add".
- **settings + capture** (`features/settings/`, `features/notifications/`): H11 Check capture copy and actions, H14
  Settings duplicates, H23 Sign out icon, H24 notification menu, C2 rationale tiles, H19 Settings rows to Lucide, H26.
- **budgets + bills + weekly + trends** (`features/budgets/`, `features/recurring/`, `features/weekly_review/`,
  `features/trends/`): H2 green as status, H12 category tiles, H16 validation, H18 past-month bars, H8 Bills vs
  recurring, H25, H14 Budgets caption.
- **auth + onboarding + update** (`features/auth/`, `features/onboarding/`, `features/update/`): H6 field border and
  step bar, H15 update sheet buttons, P7 reauth eye.

**Wave 3 (one agent): copy and categories across features (`core/money.dart`, `core/category_style.dart`,
`core/plan_text.dart`)**
- H8 vocabulary table applied app-wide, W1, P7 date format, H12 category glyphs in `core/`. Run last because it touches
  strings that wave 2 agents also edit.

**Wave 4 (tooling): `tool/shots/`**
- Fix the fixture gaps above, redraw the audit pictures, and re-run `contrast_test`, `typography_test` and the 2x tests.
