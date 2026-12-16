# Android app design audit (v0.35.0)

Date: 2026-12-16. Scope: every screen, sheet and dialog of the Flutter Android app (`apps/mobile`), with the typography hierarchy first, as the owner asked. Audit only: no app code changed.

Method: two skills together.
- **apple-design** (Apple Human Interface Guidelines, five lenses). Trace is Android-only, so only Apple's principles and foundations apply (accessibility, typography, colour, layout, motion, writing), not iOS conventions. Material 3 stands in for platform conventions. Citations name the HIG page and heading, for example `typography.md › Conveying hierarchy`.
- **unslop** (signs of generated-looking UI, then a design direction).

## Coverage

All pictures are rendered from the real widgets with real fonts, in light 1x, dark 1x and light 2x text:
- **Screens:** all 27 routes in `lib/router.dart`, drawn full length (390 × 2400 dp). Signed out: welcome, sign in, sign up. Tabs: Home, Transactions, Plan, Accounts. Pushed: Review, Weekly recap, Budgets, Bills, Trends, Credit cards, card detail, Notifications, Settings and its 11 sub-screens, design system.
- **Sheets, dialogs and menus:** 43 of them, including:
  - New entry (spent, received, moved, edit) and the receipt (spent, received, moved)
  - Review payment, Couldn't match, filters (dates, categories), month sheet, finish setup
  - account (new, edit, edit card), account order, bank picker, account picker
  - budget (new, edit), bill (new, edit), Plan your month, How this is worked out
  - spend limit, delete account, category (new, edit)
  - sign in again (both kinds), the update sheet (both states)
  - five dialogs and two menus
- **Existing shot sets:** loading and error states, the crash and not-found pages, the dock (expanded and collapsed), tablet and landscape layouts, Transactions in search and filter modes.
- **Total:** 311 pictures, in `apps/mobile/build/shots/` (git-ignored). Redraw them with `FLUTTER_ROOT=$(dirname $(dirname $(which flutter))) flutter test tool/shots/audit_shots_test.dart --update-goldens`.

Four reviewers each took one group of screens and opened every picture of it. I checked their worst findings against the pictures and the code before writing them up here.

**Not checked:**
- **Hard-to-draw sheets:** Review's long-press menu, the Trends category history, the currency, time-zone and week-start pickers, the bill date picker, the unsent-capture prompt, and the restore-draft prompt. Their builders are private or need too much setup.
- **Fixture gaps:**
  - Plan your month shows only its skeleton.
  - Settings shows "Couldn't load" (no settings in the fixture).
  - All tablet and landscape Accounts pictures show an error.
  - The iPad Transactions picture shows no rows.

  Fix the fixtures before the next audit.
- **Only on a phone:** motion feel, TalkBack reading order, and Android 14's non-linear text scaling. The pictures use the linear worst case.

## Summary

**Rating: Needs work, with four Critical findings.**

**The Critical findings:**
- Two of them lose the person's data, and their text says otherwise (sign in again, waiting entries).
- Two are layouts that break at 2x text: single-word titles split mid-word, and the New entry keypad covers the fields.

**The hierarchy:** it reads flat for four reasons that are the same on every screen:
1. **Weight, not size, carries the hierarchy.** Almost every heading, link, label and figure is semibold (600), so nothing leads.
2. **Headings look different on every screen.** One level of section heading has four styles, and sheet titles have no rule at large text.
3. **The page title is heavy and starts with a greeting.** Bricolage 34/700 on Home reads "Hi, Amegh", and the title doubles at 2x text.
4. **Colour is spent on chrome, not content:**
   - 10 hard-coded iOS hues on icon chips
   - orange links in every card
   - peach, teal and red washes
   - gradient avatars
   - red and orange each meaning several things

**Larger text, everywhere:** text grows but icons, rings, discs and fixed-height cards don't. At normal size, list subtitles are cut to one line, which hides the part that explains a switch.

**Thesis of the app:** "how much can I spend today". Home's hero figure and Plan's "Left to spend" carry it.

**Signature:** the ember bar that marks today in the week chart. It's the one element the app could be remembered by, but the ember is also used for every link, so it doesn't stand out.

**How the report is laid out:**
- **Part 1:** findings that apply to the whole app (typography, colour, layout, copy).
- **Part 2:** patterns found again and again across screens.
- **Part 3:** each screen and sheet in turn.
- **At the end:** the order of work.

## Critical

### C1. Amber text fails contrast (3.99:1)

**Fixed on develop, 2026-12-16:** new `amberText` token (light `#935800`: 5.77:1 on card, 5.24 on bg, 4.79 on card2; dark `#FFB547`). The receipt waiting line and Weekly recap's "left" text use it. `test/contrast_test.dart` checks it, and `test/typography_test.dart` fails on amber used as a text colour, including across lines.
- **What:** the amber token `#B86E00` on a white card measures **3.99:1**. It is used as 13 sp text for the "waiting" line on the transaction receipt (`lib/features/activity/ledger_receipt_parts.dart:85`).
- **Why:** `accessibility.md` and `color.md › Inclusive color` say text up to 17 pt needs 4.5:1. `test/contrast_test.dart` doesn't cover `amber` used as text.
- **Fix:** use `onWarningSurface` (`#6B4A00`) for text, or a darker amber. `#9A5C00` on white is 5.38:1. Keep `amber` for icons and bars only. Add amber-as-text to the contrast test, or ban `color: c.amber` on `Text`.

### C2. "Sign out instead" deletes waiting entries while saying they are kept

**Fixed on develop, 2026-12-16:** "Sign out instead" keeps the entries (`keepSaves: true`) and deletes this phone's push token. The send-or-delete dialog answers only by its buttons: a tap outside and the system back both do nothing. "Delete them" is red and says deleted entries can't be brought back. Covered by tests in `test/offline_saves_test.dart`; the phone check is qa-matrix row 333.
- **What:**
  - **Sign in again sheet:** it tells the person "Your changes are kept." (`reauth_sheet.dart:17,19`). But its "Sign out instead" calls `endSession(container, …, tellServer: false)` with no `keepSaves` (`reauth_sheet.dart:133`). `keepSaves` defaults to false (`lib/core/auth/session.dart:253`), so entries still waiting to send are wiped with no warning.
  - **"Send waiting saves" dialog:** shown when another account signs in, its "Don't send" and a tap outside (`barrierDismissible` defaults to true) both lead to the wipe. The dialog never says that.
- **Why:** `alerts.md` and the destructive-action rule in `design-principles.md` (Agency: recover from mistakes) say an action that can't be undone must say so and ask. The copy says the opposite of what happens.
- **Fix:**
  - **Sign out instead:** pass `keepSaves: true`, or ask first with `confirmDestructive("Sign out and delete 2 entries waiting to send?")`.
  - **The dialog:** set `barrierDismissible: false`, and rename "Don't send" to "Delete them" in expense red, with the body "These entries will be deleted from this phone. This can't be undone."
  - **Tests:** add a test for both paths. This is a data-loss bug, so it goes before any design work.

### C3. Single-word titles split mid-word at 2x text

**Fixed on develop, 2026-12-16:** `SheetHeader` measures the title. When it doesn't fit between the actions, the actions get their own row and the title its own row below, wrapping only at word breaks. Both action slots are equal width, so a lone Cancel keeps the title centred. `DayHeader` stacks its action under the date above 1.3x. The "Extra SMS senders" bar title scales down instead of truncating. Tests: `test/sheet_header_test.dart`, `test/day_header_test.dart`.
- **What:** `SheetHeader` (`lib/shared/sheets.dart:220-279`) gives the title only the width left between its two actions and allows 2 lines, with no guard for a single long word. `DayHeader` (`lib/shared/widgets/time_labels.dart`) does the same next to "Confirm all". Seen in:
  - "Filter / s" (filters sheet)
  - "Categ / ory" (category filter)
  - "Orde / r" (account order)
  - "26 Septembe / r" (Review day header)

  Longer titles drift right of centre and get cut off: "Finish setu…" (loses "2 of 5"), "Edit transact…", "My own daily am…", "Extra SMS se…".
- **Why:** `typography.md › Keep text truncation to a minimum` and `› Consider adjusting your layout at large font sizes`: stack text above secondary items when space is tight.
- **Fix:** one change in `SheetHeader`. When the title doesn't fit on one line, put the actions on their own row and the title on a full-width row under them, left-aligned. For `DayHeader`, stack "Confirm all" under the date above 1.3x, the way `SectionHeader` already does (`stackSectionAction`). Always reserve a trailing slot as wide as the leading one, so a header with only "Cancel" stays centred at 1x.

### C4. At 2x text, New entry's keypad covers the fields

**Fixed on develop, 2026-12-16:** above 1.3x the keypad sits in the scroll under the amount, in a fixed slot so nothing remounts, and only the primary button stays pinned. Keypad digits and the Spent / Received / Moved labels are capped at 1.3x, and the switch is always one row. On the bill sheet the repeat unit becomes a dropdown above 1.3x. Budget and bill sheets get bottom room. At 1x nothing changes. Tests in `manual_transaction_test.dart`, `recurring_test.dart` and `budgets_test.dart`; the phone check is qa-matrix row 334.
- **What:** at 2x text the keypad stays pinned and leaves about 10 dp of scroll room between it and the amount panel. Category, payee and From/To can't be seen and can only be reached by scrolling blind (`sheet_add_spent|received|moved|edit_light_2x`). The Spent / Received / Moved switch also wraps, with "Moved" alone on a second row. Budget and bill sheets show the same problem: the pinned button covers "Carry over…" and the repeat picker.
- **Why:** `typography.md › Consider adjusting your layout at large font sizes`; `layout.md › Adaptability`: functions stay reachable at every size.
- **Fix:** above 1.3x, stop pinning the keypad. Put it in the scroll, or show it only while the amount field has focus, and keep only the primary button pinned. Cap the keypad digits and the kind-switch labels at 1.3x (`MediaQuery.withClampedTextScaling`): they're short and stay readable. Add bottom padding equal to the pinned bar on every sheet with a pinned action.

# Part 1: app-wide findings

### Typography

#### T1. Weight carries the hierarchy, so nothing leads (High)

**Fixed on develop, 2026-12-16:** the page title is 34/600; `titleLarge`, `titleMedium`, `labelLarge`, `MoneySize.medium` and `row` are 500; `home`, `hero` and `display` stay 600. Bricolage has no 500 file, so `headlineSmall` (24) and `MoneySize.large` (28) stay 600. The Bold font files are gone, since nothing renders 700. Hand-set w600 is kept only for selected states, unread titles, dialog confirms and tiny fills.
**What:** 600 is the default weight across the scale:
- `titleLarge` 20/600, `titleMedium` 17/600 and `headlineSmall` 24/600
- `labelLarge` 16/600, which every link uses
- every `MoneySize` at 600
- the group headers at 600
- the page title at 700

On Home, these all sit at the same visual weight:
- "Accounts"
- "See all" (also orange)
- "₹1,23,456.00" on the card
- "+₹5,710.20" in the rows

A row's amount (15/600, coloured) outweighs the row's title (15/500). The eye finds no order below the hero figure.

**Why:** `typography.md › Conveying hierarchy`: adjust weight, size and colour "to emphasize important information". Weight is one tool among three, not the default. unslop's Type pass: "hierarchy comes from size and color, not from weight", with 600 at most for rare emphasis.

**Fix** (in `buildTheme` and `MoneySize`):
| Role | Now | Proposed |
| --- | --- | --- |
| `displaySmall` (page title) | 34/700, tracking −0.8 | 34/600, tracking −0.4 |
| `headlineSmall` | 24/600 | 24/500 |
| `titleLarge` (section title) | 20/600 | 20/500 |
| `titleMedium` (card title, sheet title) | 17/600 | 17/500 |
| `labelLarge` (links, buttons) | 16/600 | 16/500 |
| `MoneySize.home`, `hero`, `display` | 600 | keep 600: the figure is the one thing that leads |
| `MoneySize.large`, `medium` | 600 | 500 |
| `MoneySize.row` | 15/600 | 15/500, same as the row title; colour alone marks income and expense |

Result: 600 only on the page title and the screen's main figure, and 500 everywhere else that needs emphasis. Body text stays 400. Update `test/typography_test.dart`, which pins the weights.

#### T2. Four styles for one heading level (High)

**Fixed on develop, 2026-12-16:** there are now two roles. The section title (`SectionHeader`, 20/500) is used on Home, Plan ("Money" became "Tools"), Weekly recap, Trends and the Accounts wallet. The group label (`labelMedium` 13/500 ink2) is used by `GroupedSection` headers and the day headers in Transactions and Review. `test/heading_roles_test.dart` checks both.
**What:** a heading above a group of content is drawn four ways:
| Where | Widget | Style |
| --- | --- | --- |
| Home ("Accounts", "Latest transactions"), Weekly recap ("Top categories") | `SectionHeader` | 20/600 ink |
| Accounts ("Money you have", "Cards"), Settings ("You", "Appearance") | `GroupedSection.header` | 13/600 ink2 |
| Plan ("Money") | group label | about 15, grey |
| Transactions ("Today", "Yesterday"), Review ("26 September") | day header | 15 to 17/600 ink2 |

Moving from Home to Accounts, the same kind of heading shrinks from 20 sp black to 13 sp grey.

**Why:** `layout.md › Visual hierarchy`: group related items and keep the order clear. `typography.md › Conveying hierarchy` also asks you to minimise variation. unslop: "Too many sizes and weights on one screen".

**Fix:** two heading roles, each with one rule:
- **Section title** (`titleLarge`, 20/500 ink): a block of content on a dashboard screen (Home, Plan, Weekly recap, Trends). Plan's "Money" becomes one too.
- **Group label** (`labelMedium`, 13/500 ink2, sentence case, 24 above and 8 below): only directly above an inset grouped list (Accounts, Settings, sheets). Day headers in Transactions and Review use the group label too, with the day total right-aligned in the same style.

Write the rule into `docs/guidelines/design.md` section 4 and use `SectionHeader` and `GroupedSection` only.

#### T3. The page title: a greeting, too heavy, and twice as big at 2x (High)

**Fixed on develop, 2026-12-16:** Home's title is "Home". Large titles grow at most 1.3x (`largeTitleCap`); a long word scales down rather than splitting. Tests: `test/large_title_test.dart`, and title finders scoped with `pageTitle()`. Still open: at 2x a section title (20 sp, so 40 sp) reaches about the same size as the capped page title (about 44 sp), and "Latest transactions" wraps. Consider capping section titles at about 1.6x.
**What:**
- **Greeting:** Home's title is "Hi, Amegh" (`home_screen.dart:160`).
- **Weight:** the title is Bricolage 34/700 with −0.8 tracking.
- **At 2x text:** it grows to about 68 sp and fills two lines, pushing the hero card down. Its weight then dominates everything except the figure (`home_light_2x.png`).

**Why:**
- unslop Copy pass: no greeting headlines. The title names the context.
- `typography.md › Prioritize important content when responding to text-size changes`: when people enlarge text, they "don't expect the tab titles to increase in size". The content they care about should grow first.

**Fix:**
- **Home title:** name the context, such as today's date ("Wednesday, 16 December"), or "Home" to match the dock. The name can stay in the avatar.
- **Weight:** 600, per T1.
- **Scaling:** wrap tab-root page titles in a `MediaQuery` text scaler clamped to 1.3, so the content grows and the title grows less. Keep the 200% route test.

#### T4. Money in three formats (Medium)
**What:**
| Where | Format |
| --- | --- |
| Home hero, Plan, Budgets, Accounts net worth | `₹1,540`, `₹11,530`: whole rupees |
| Home account cards | `₹1,23,456.00`, `₹4,500.00 owed`: paise |
| Accounts list | `₹1,23,456.00` for a bank, but `₹4,500 owed` for a card |
| Rows and the receipt | `₹5,710.20`, `−₹250.00`: paise |

The same ICICI card reads `₹4,500.00 owed` on Home and `₹4,500 owed` on Accounts.

**Why:** unslop Type pass: "one format across the screen". `color.md › Best practices` and `design-principles.md` (Familiarity: consistency).

**Fix:** one rule in `lib/core/money_display.dart`:
- **Balances and summaries** (cards, account rows, hero, net worth, budgets): whole rupees.
- **Transaction amounts** (rows, receipt, review): paise, since an exact bank amount matters there.

Apply it in `account_card.dart` and the Accounts rows, and pin it in the money golden test.

**Fixed on develop, 2026-12-16:** one rule in `lib/core/money_display.dart`: `balanceText`, `cardBalance`, `balanceAmount` are whole rupees (Home cards, Accounts rows, pickers, Review and entry balance lines, wallet, card detail, Weekly recap); a transaction amount keeps paise. The same card now reads `₹4,500 owed` everywhere. Tests: `test/formats_type_test.dart`, `test/card_figure_test.dart`. Web: Accounts rows (`account-row.tsx`) still use paise for a bank and the card account detail uses `cardFigure` without `whole`.

#### T5. Negative tracking makes the sign touch the figure (Medium)
**What:** `MoneySize.display` is 40 sp with −1.0 tracking and `home` is 56 with −1.4. On the receipt, `−₹250.00` is set so tight that the minus touches the ₹ (`transaction_sheet_light_1x.png`).

**Why:** `typography.md › If necessary, adjust tracking`: tracking follows the type's own optical design. Bricolage Display is already tight.

**Fix:**
- **Tracking:** halve it: `home` −0.7, `hero` −0.6, `display` −0.5, `large` −0.3.
- **Signs:** render the sign as its own span with +1 tracking, or put a thin space (U+2009) between the sign and ₹. Do this only in display sizes; rows already read fine.

**Fixed on develop, 2026-12-16:** tracking home -0.5, hero -0.4, display -0.2, large -0.2, medium 0 (a first try at the audit's halved values left 1 px at display). A pixel test checks a gap between the minus and the ₹ at every size.

#### T6. Two greys that read as one (Medium)
**What:** `bodySmall` (13/400 ink3) is used 174 times and `bodyMedium` (15/400 ink2) 87 times, so most secondary text is small and grey. ink2 and ink3 differ by only **1.34:1** in light and **1.31:1** in dark. Most people can't tell the two roles apart, so "secondary" and "muted" collapse into one grey, and with it a level of hierarchy.

**Why:** unslop Color pass: three text roles, primary, secondary and muted, and they must read apart. `dark-mode.md › Text`: primary, secondary and tertiary label colours exist to be told apart.

**Fix:** pick one of these:
- **Two roles only:** ink for content, ink2 for everything secondary. Retire ink3 as a text colour and keep it for placeholders and disabled.
- **Keep three:** spread them further apart by darkening ink2. Light ink2 `#3F3F45` against the current ink3 `#686870` gives 1.89:1, and ink3 stays 5.01:1 on bg. Do the same in dark, and measure both with `test/contrast_test.dart`.

The first is simpler and suits a calm app.

**Fixed on develop, 2026-12-16:** kept three roles. ink3 cannot go lighter (it is 4.58:1 and 4.56:1 on card2), so ink2 moved: light #55555B to #48484E (ink2 to ink3 1.34 to 1.64, ink to ink2 2.08), dark #A6A6AC to #B8B8BE (1.31 to 1.61, ink to ink2 1.75). ink3 still 4.5:1 or more on bg, card, card2 in both themes.

#### T7. Rows are a size smaller than the content around them (Medium, judgment)
**What:**
- **Rows:** title 15/500, amount 15/600, meta 13.
- **Around them:** 20 sp section titles above the lists and a 17 sp body in sheets.
- **Effect:** the rows, the app's main content, are the second-smallest text on screen. At 1x, `transactions_light_1x.png` reads small next to the header controls.

**Why:** `typography.md › Ensuring legibility` gives 17 pt as the iOS default. Material 3's body is 16 sp. Calling 15 sp "too small" is judgment for an Android app, not a rule.

**Fix:** set row title and amount to 16 (`bodyLarge` / `MoneySize.row` at 16/500), and keep meta at 13 in ink2 (T6). Check `no_shift` tests, since row height grows by about 2 dp.

**Fixed on develop, 2026-12-16:** row titles (`rowTitleStyle`, bodyLarge 16/500; `ListRow` already was) and `MoneySize.row` are 16; subtitles stay 13. Skeletons follow.

#### T8. Smaller type issues (Low)
- **Weekly recap's "2 days went over":** the 2 is a large red bold numeral beside 15 sp text. This is decoration, not hierarchy. Make it `MoneySize.medium` in ink, with the sentence in body.
- **Weekly recap's top categories:** the percent labels (67%, 33%) sit under the bars at 12 sp, left-aligned and away from the bar ends. Move them to the right of the label line, like the amount.
- **Trends "By category":** the column header "usual (5 months)" floats above the rows with no alignment to the "usual ₹15,000" column under it. Align it to that column, or drop it and keep "usual" in each row.

**Fixed on develop, 2026-12-16:** Weekly recap's days over is a `MoneySize.medium` ink numeral (hidden at 0) with a 16 sp sentence; the share percent sits on the label line after the amount; Trends' floating "usual (N months)" header is dropped (each row says "usual"). Section titles are also capped at 1.6x text so the page title stays larger at 200%.

### Colour and chrome (unslop)

#### K1. Ten hard-coded iOS hues on icon chips (High)

**Fixed on develop, 2026-12-16 (shared part):** `RowIcon` and `TileIcon` are neutral (`card2` fill, `ink2` glyph, both themes) and ignore a colour unless `meaningful: true` (or `RowIcon.tinted`). `RowColors` is marked deprecated for chips but not deleted: feature files still pass it, and the few that should be meaningful (income or expense, a person's category colour, warning or error) need `meaningful: true` from the features pass. Tests: `test/quiet_colour_test.dart`.
**What:** `RowColors` in `tokens.dart:352` holds Apple's iOS system colours as fixed hex values (`#34C759`, `#FF9500`, `#007AFF`, `#5856D6` and others), and has 169 uses. In Settings every row icon has a different colour: purple, red, green, pink, teal, blue (`profile_light_1x.png`). Accounts uses purple for cards and indigo for "Change the order". Budgets uses purple, blue and orange.

**Why:**
- `color.md › System colors`: "Avoid hard-coding system color values".
- `color.md › Best practices`: "Avoid using the same color to mean different things". Indigo is both the "Needs" chart series and the Plan-settings icon.
- unslop Icons pass: icons take the colour of their text role and never get their own colours.

**Fix:**
- **Icon chips:** neutral, card2 fill with an ink2 icon.
- **Colour where it means something:** income and expense marks, a category's own colour dot (which the person chose), and status: warning amber, error red.
- **The palette:** delete `RowColors` except the category palette, rename that `CategoryColors`, and make the design-system test ban `RowColors` in rows.

#### K2. Coloured washes, gradient avatars and glows on surfaces (High)

**Fixed on develop, 2026-12-16 (features part):** budget slab washes and the glow pulse (swell and buzz stay), the Plan tiles' washes, the Weekly recap corner wash, the Home "Plan your month" title (ink, ember chevron) and Review sender avatars (quiet disc) are done; unused `Slab(tint:)` args dropped.

**Fixed on develop, 2026-12-16 (shared part):** `HeroCard` is a solid `heroSurface` (the `heroHome*` and `heroPlan*` stops equal it, so `HeroTint` changes nothing); `ProfileAvatar` and `InitialsAvatar` are quiet discs; the brand mark has no glow; `GlowBar` is a flat fill; the `Slab` corner glow needs `glow: true`. Still open in features: budget row radial washes and glow pulse, the Weekly recap peach corner wash, Review sender avatars, `Slab(tint:)` callers that should drop it, and the web washes in `packages/ui-tokens`.
**What:**
- **Hero washes:** the Home hero card fades to peach (`heroHomeEnd #FDE6D6`), the Plan hero to teal (`#D8EFEC`), and the Weekly recap card has a peach corner wash.
- **Budget rows:** red and amber radial washes in their corners. The Budgets tile on Plan has a green wash.
- **Avatars:** the profile avatar is a purple gradient disc (`profile_button.dart:69`), and Review's sender avatars are pink gradient discs.
- **Glows:** budget rows pulse a glow in their own colour (`budgets_screen.dart:733`, blur 26 at 40%), and the brand mark a violet glow (`brand_mark.dart:71`, `AppFixed.glowViolet`).

**Why:**
- unslop Surfaces and color: radial colour washes, hue gradients on surfaces, colored glows.
- `branding.md`: brand defers to content.

The two hero tints (peach on Home, teal on Plan) also give two screens two different worlds.

**Fix:**
- **Cards:** solid `card` with a hairline.
- **Ember:** only on the today bar and tick and the screen's one action.
- **Budget state:** shown by the bar colour and the "Over by" text, not a wash.
- **Avatars:** the quiet style (card2 fill, ink initial), which `ProfileButton` already has as `quiet`. Review's senders use the bank or category icon.
- **Glows:** remove the budget glow pulse and the brand-mark glow.

#### K3. The ember is spent on every link (Medium)

**Fixed on develop, 2026-12-16 (shared part):** `SectionHeader` action is ink at 500 with a trailing chevron-right that scales with the text, and the theme's `TextButton` default is ink. `link` stays available for the one primary action. Features that set `c.link` on their own links still need the pass.
**What:** orange 16/600 links appear on almost every card: See all (×2 on Home), Plan your month, Add an account, Add a card, Change split, Edit budgets, Sort these, Confirm all, Add. Plan alone has five orange text actions.

**Why:** unslop Color pass: one accent, used rarely, for the primary action, the selection or the one number that matters. `color.md › Best practices`, one colour one meaning: the ember means "today" in the chart and "tap me" everywhere else.

**Fix:** text links in ink at 500 with a trailing chevron where they navigate ("See all ›"). Keep the ember for the one primary action per screen and the today mark. "Confirm all" on Review is that screen's primary action and can keep it.

#### K4. Chart colours outside the palette (Medium)

**Fixed on develop, 2026-12-16:** `bucketColor(c, bucket)` is needs ink, wants ember, saved green on Plan, Trends and Budgets; the net-worth bar is ink steps with owed in a quieter red.
**What:**
- **Plan's split card and Trends:** Needs indigo `#5B5BD6`, Wants orange, Saved green.
- **Accounts' net-worth bar:** Cash and bank blue, Owed red.

Indigo and blue appear nowhere else in the Graphite palette. `CLAUDE.md` for the theme says the card palette avoids blue on purpose.

**Why:** unslop Details: "One accent per chart", the rest in neutral steps. `color.md › Best practices`.

**Fix:**
- **Needs, wants, savings:** Needs ink (the bulk), Wants ember (the series people manage), Saved income green.
- **Net worth:** "have" in ink, "owed" in expense red at reduced strength.
- **Trends:** past months already use neutral steps, which is right. Keep the same three colours on the current month.

### Layout and conventions

#### L1. At 2x text, icons and cards don't grow with the text (High)
**What:** in `home_light_2x.png`:
- **Icons:** the bell, avatar, eye and chevrons stay at 1x size, and the trend arrow beside "₹260 less…" is about 10 dp next to 30 sp text.
- **Account cards:** they keep a fixed height, so names truncate ("HDFC Savi…", "ICICI Credi…").
- **"See all":** it moves under the title, as designed, but in orange at 32 sp it's the loudest thing on the screen.

**Why:**
- `typography.md › Increase the size of meaningful interface icons as font size increases`
- `typography.md › Keep text truncation to a minimum`
- `typography.md › Consider adjusting your layout at large font sizes`

**Fix:**
- **Icons:** size them from `MediaQuery.textScalerOf(context).scale(base)`, capped at 1.6x for the trend arrow, chevrons and the eye. The bell and avatar can stay fixed as chrome.
- **Account cards:** let the name wrap to two lines and grow the card height with the text scale. The swipe deck can be taller.
- **"See all":** gets quieter with K3.

#### L2. Two month steppers (Medium)
**What:** Plan's stepper is plain chevrons beside "November 2026". Budgets' and Weekly recap's are round white buttons.

**Why:** `design-principles.md` (Familiarity: consistent patterns).

**Fix:** one `PeriodStepper` in `lib/shared`, with the round buttons, since they meet the 48 dp target. Use it on all three.

#### L3. One-row groups in Settings (Medium)
**What:** "Plan & money", "Notifications", "Bank messages" and "Categories" are groups with one row each. Two repeat their own label: the "Notifications" group holds a "Notifications" row.

**Why:** `layout.md › Group related items`. A one-item group is a heading with nothing to group. unslop Spacing: groups should read as groups.

**Fix:** one "Money and data" group holding Plan settings, Notifications, Capture and status, and Manage categories. Or drop the labels on one-row groups and let the row title carry it.

#### L4. The Transactions segmented control is crowded (Medium)
**What:** "All Spent Income Moved" sits in a pill with about 4 dp between labels. "Spent Income Moved" reads as one phrase (`transactions_light_1x.png`).

**Why:** `layout.md › Visual hierarchy`: spacing shows grouping.

**Fix:** a minimum of 12 dp horizontal padding per segment. If four don't fit at 360 dp, use three ("All", "Spent", "Income") and put Moved in Filters. The large-text kind picker already exists.

#### L5. Accounts shows the accounts twice (Low)
**What:** the Accounts tab lists every account in "Money you have" and "Cards", then shows them again as a wallet of swipeable cards under an "Accounts" heading. Home shows the same wallet.

**Why:** `design-principles.md` (Simplicity: has every element earned its place?).

**Fix:** keep the wallet on Home, where it's the visual moment, and drop it from the Accounts tab. Or keep it only on Accounts and use a plain list on Home. Decide which screen owns it.

### Copy

#### W1. Copy (Medium)
- **Greeting:** "Hi, Amegh" (see T3).
- **Home hero:** "₹260 less than by now last week" is awkward. Use "₹260 less than this time last week".
- **Plan hero:** "Rough: 4 payments waiting in Review (₹3,450) aren't counted yet" opens with a label nobody knows. Use "4 payments in Review (₹3,450) aren't counted yet", with confidence shown by the dot alone.
- **Review:** the chip "Notification · verify" mixes a source and an instruction. Use "From a notification" and leave verifying to the sheet.

# Part 2: patterns across screens

Each pattern is one fix in a shared widget or token, and it clears many of the screen findings in Part 3.

### P1. Icons, rings and discs stay small while the text doubles (High)
**Fixed on develop, 2026-12-16:** Added `scaledIconSize` (`lib/shared/scale.dart`, 1.6x cap) and used it for `RowIcon` (token and glyph), row, receipt and Budgets status chevrons and icons, `TileIcon`, the battery discs, Bank apps letters, `LiveRing` (figure fitted inside), the sign-in eye, status pills and inline error icons. Left for later groups: dock icons, Home trend arrow, rationale bullets, category chips, Credit cards ring, Trends axis, account card height.
- **Icons:**
  - `RowIcon` 32/17 and row chevrons 22 (`rows.dart:235,249,381`)
  - receipt chevrons 16 (`ledger_receipt_parts.dart:133`)
  - the eye toggle 20 (`auth_widgets.dart:170`)
  - error-state tiles 56, inline error and stale icons 20
  - dock icons 26
  - the Home trend arrow about 10
  - Budgets status icons 12
  - rationale bullets 24
  - category icon chips 22
- **Rings and discs:**
  - Budgets hero ring, `LiveRing` 64 dp, where "80%" breaks to "80 / %"
  - Credit cards 36% ring
  - battery step discs 26, where the numbers spill out
  - Bank apps letter avatars, where the letters spill out of the circles
- **Axis labels:** Trends' month labels.
- **Cards:** account cards keep their height, so names truncate ("HDFC Savi…").

**Why:** `typography.md › Increase the size of meaningful interface icons as font size increases`.

**Fix:** one helper, `scaledIcon(context, base, max: 1.6)`, built on `MediaQuery.textScalerOf(context)` (as `RoundIconButton.iconSizeOf` already does, `rows.dart:24`). Use it in `RowIcon`, the chevrons, `TileIcon`, the status icons, the rings and the discs. Above 1.3x, size rings and discs from the scaled text, or replace the ring with text ("36% used"). Account cards grow with the text and allow 2 lines for the name.

### P2. List subtitles cut to one line at normal size (High)
**Fixed on develop, 2026-12-16:** `ListRow` title and subtitle take 2 lines at every size; Check capture's fix action is the row value; settings skeleton rows count up to 2 lines.
`ListRow` sets `maxLines: large ? null : 1` (`rows.dart:355`). Below 1.3x, every subtitle loses its useful half:
- the notification-kind descriptions ("The day before and on the day, f…")
- "Blocked in Android settings. Tap to …"
- "Accept any bank-style se…"
- "Unspent money from last month raises t…"
- "Off: it shows as due and waits for you to…"
- Check capture's fix action, which never shows
- "ICICI Credit …" in the account picker

**Why:** `typography.md › Keep text truncation to a minimum`.

**Fix:** let subtitles take 2 lines at every size (`subtitleMaxLines: 2` by default), and let titles take 2 lines.

### P3. In light theme, grouped sections on sheets are invisible (High)
**Fixed on develop, 2026-12-16:** `SheetSurfaceScope` (set by `showAppSheet`) makes `GroupedSection` and the receipt group `card2` in light; dark unchanged.
In light, `GroupedSection`'s white card sits on the white sheet, so the group has no edge. Dark draws it. Seen on:
- the receipt and Review payment
- Couldn't match, the month sheet, the bank picker
- the account and category sheets ("Archive category" floats with no container)

**Why:** `layout.md › Group related items`. The same structure has to show in both appearances.

**Fix:** on sheets, groups use `card2` (or `bg`) in light. One token for "group on sheet", set in `GroupedSection` when it sits inside a sheet.

### P4. Red, orange and amber each mean several things (High)

**Fixed on develop, 2026-12-16 (features part):** Sign out ink, Archive category and account not red, recurring kind switch neutral, Battery wording, Check capture optional problems neutral ("Could be better"), New entry panel neutral.

**Fixed on develop, 2026-12-16 (shared part):** the dock Review badge (dock and collapsed pill) is ink with `onPrimary` text. The rest (amber, Sign out, "On" status) is in features.
- **Red:** money out, the review badge on the dock, Sign out (reversible), Archive (reversible), Delete account (permanent), and the selected "Spent" segment.
- **Orange ember:** "today", every link, Cancel in every dialog, and the "Plan your month" title on an ember wash.
- **Amber `#FF9500`:** the Wants bucket and the budget near-limit warning, so "Wants" reads as a warning.
- **"On":** a good state on Bank messages ("Keep capture running: On"), a bad one on the Battery screen ("Battery optimisation: On").
- **Check capture:** optional and required problems look identical in amber.
- **Two link colours on Plan:** teal "How this is worked out" (`heroPlanLink`) beside ember links.

**Why:** `color.md › Best practices`: "Avoid using the same color to mean different things".

**Fix:** one meaning per colour:
- **Red:** only money out and permanent deletes.
- **Ember:** only today, plus the one primary action per screen.
- **Amber:** only warnings that need action.
- **Dialogs:** Cancel in ink.
- **Badges:** in ink.
- **Status values:** say what they mean ("Battery saver limits Trace"), not a bare "On".

### P5. Destructive actions confirmed the wrong way round (High)
**Fixed on develop, 2026-12-16:** Delete transaction has no dialog (Undo snackbar only); Delete account's button is red (`ProgressButton(destructive: true)`) and its paragraph is ink with only "cannot be undone" in red. The sign-out paths in C2 were fixed earlier.
- **Reversible actions that ask first:** Delete transaction asks first even though it offers Undo, which breaks the repo's own rule in `lib/shared/CLAUDE.md`.
- **Permanent actions that don't ask:** the sign-out paths in C2 delete with no confirmation.
- **Weak styling:** Delete account's final button is the default black, while its explanation paragraph is all red.

**Why:** `alerts.md`: alerts for permanent loss, Undo for the rest.

**Fix:**
- **Reversible actions** (delete transaction, archive): act at once and offer Undo, with no dialog.
- **Permanent actions:** a `confirmDestructive` dialog that names what is lost, with a red primary button (`ProgressButton(destructive: true)`).

### P6. Missing data looks like data, and you can't tap it (Medium)
- "Bank: Not listed" on an account that is plainly HDFC.
- "Due day not set" styled like a real due-date pill.
- "Limit: Add the limit on the account" in bold as a value.
- "Waits for you".
- Empty capture log with no action.

**Why:** `writing.md`: empty states invite the next action.

**Fix:** a missing value shows as a tappable ember "Add due day ›" or "Set bank ›" that opens the right sheet, and a neutral placeholder elsewhere.

### P7. One thing drawn several ways (Medium)
| What | Ways it is drawn |
| --- | --- |
| Month steppers | 3 (bare chevrons on Plan; round buttons on Budgets and Weekly recap, where the round back button and the previous-week button look identical) |
| Retry buttons | 3 (tonal, inline text, ember text) |
| Segmented controls | 2 styles (`SegmentedPills` vs the indigo `BucketPicker`) |
| Password fields | 2 (`AuthTextField` vs a stock `TextField` on sign in again) |
| Category tile | 2 (rounded square on the receipt and Categories, circle in rows) |
| Money on one screen | 2 formats (`₹1,23,456` and `₹1,23,456.00` on Accounts) |
| Date formats | 3 (`26/9/2026`, `2 Nov to 8 Nov`, `1 Nov – 28 Nov`) |
| "Done" on sheets | usually trailing, leading on How this is worked out |

**Why:** `design-principles.md` (Familiarity: consistent patterns).

**Fix:**
- **Steppers and Retry:** one `PeriodStepper` and one Retry style.
- **Date formats:** `d MMM` everywhere.
- **"Done":** trailing on every sheet.

### P8. Tap targets sized for iOS (Medium)
**Fixed on develop, 2026-12-16:** `AppSizes.tapTarget` is 48.
`AppSizes.tapTarget = 44` (`tokens.dart:437`) is Apple's minimum. Android's is 48 dp. It sets the size of icon chips, colour swatches and button minimums.

**Fix:** 48.

### P9. Icon-only navigation and controls (Medium)
- **The dock:** four icon-only tabs. Plan (pie) and Accounts (wallet) are ambiguous, and nothing grows at 2x.
- **Gestures with no visible control:** Review (swipe to confirm), Extra SMS senders (swipe to remove), and account order (drag only, with no TalkBack move actions).
- **Same icon, different meanings:** the tag glyph stands for every category, and the wallet glyph for every account, including cards.

**Why:** `tab-bars.md › Best practices` (labelled tabs) and Material 3's navigation bar. `accessibility.md`: gestures need a visible or assistive alternative.

**Fix:**
- **Dock:** `labelSmall` labels under the icons.
- **Gestures:** a visible trailing control for each one, plus `CustomSemanticsAction`s for reordering.
- **Glyphs:** the real category icon, or a letter fallback, and `accountIcon(type)` for accounts.

### P10. Dialogs (Medium)
**Fixed on develop, 2026-12-16:** `AppAlertDialog` keeps 24 dp padding at 2x; Cancel and Not now are ink, primaries ink w600, losses red w600 (`dialogActionStyle`); `dialogTheme.actionsPadding` 24.
- **Cancel's colour:** every dialog colours Cancel in the ember. In dark, "Cancel" (`#F0A86A`) and "Sign out" (`#FF7B6E`) are near-identical warm tones.
- **Padding at 2x:** `AlertDialog` cuts its own padding from 24 to about 8 dp, so the text runs to the edge.
- **No clear primary:** "Not now" and "Continue" look the same on the notifications prompt.

**Fix:**
- **Theme:** `dialogTheme` with fixed 24 dp padding, and Cancel in ink.
- **Primary action:** set apart with weight or fill.

# Part 3: screen by screen

Findings already covered in Part 1 or Part 2 are left out, except where a screen is the worst case. Each line: [severity] what, then the fix.

## Signed out

**Welcome tour** (`lib/features/onboarding/onboarding_screen.dart`)
- [Medium] At 2x the illustration gets smaller (clamped to 1.3x, then `FittedBox` shrinks it, l.186-188). The SMS card text falls to about 10 sp, below the 12 sp floor. Fix: above 1.3x, drop the illustration and give the room to the text.
- [Medium] Titles have hard `\n` breaks ("Every bank alert,\nturned into a record", l.46), which leave a one-word line at 2x. Fix: no `\n`; let the text wrap.
- [Low] The result row sits at 25% opacity for 55% of each loop, so the payoff line is unreadable most of the time. Fix: start it at 60% or more.
- [Low] Ember and slate radial washes; inactive page dots about 1.4:1. Fix: one quiet wash or none; dots in full ink3.

**Sign in** (`lib/features/auth/sign_in_form.dart`, `auth_widgets.dart`, `auth_backdrop.dart`)
- [High] On the dark look, field outlines use 10% white `glassBorder` on `#1C1C1F` over about `#232326`, which is about 1.2:1, so the fields barely read as fields (`auth_widgets.dart:96-98`). Fix: `c.fieldBorder` (3:1), as the light look already does.
- [Medium] The title "Welcome\nback." is a greeting with a forced break and a trailing period, and the subtitle adds nothing. Fix: "Sign in".
- [Low] Ember glow, slate glow and a full-screen dot grid. Fix: drop the grid and halve the glow.

**Sign up** (`sign_up_form.dart`, `sign_up_steps.dart`)
- [High] Step progress is invisible: inactive segments are 3 dp, about 1.1:1 against the backdrop, so "step 1 of 3" isn't visible. Fix: ink3 at 40% or more, 4 dp, plus a visible "Step 1 of 3".
- [Medium] Step 1 says the same thing three times (title, subtitle, placeholder). Fix: drop the placeholder or the subtitle.
- [Medium] At 2x, "Already have an account? Sign in" wraps left-aligned with "Sign in" centred under it. Fix: centre both.
- [Low] Hype copy: "It protects every rupee you track." Fix: "At least 10 characters, not your email."

**Sign in again sheet** (`lib/features/auth/reauth_sheet.dart`): C2, plus:
- [High] No "Forgot password?". The only way out is the destructive sign-out. Fix: the same link as the sign-in form.
- [Medium] A stock Material password field with no show/hide eye. Fix: reuse `AuthTextField(secure: true)`.
- [Medium] The disabled Sign in button is about 1.3:1 and doesn't say why it's disabled. Fix: keep it enabled and validate on tap.

## Tabs

**Home** (`lib/features/home/`)
- [High] At 2x: account card names truncate, "See all" stacks about 8 dp off the title's column, and the trend arrow stays 10 dp beside two wrapped lines. Fix: P1, plus remove the `TextButton` padding when stacked.
- [Medium] Uneven gaps between sections: about 60 dp above "Latest transactions" and about 35 above "Needs you". Fix: one `AppSpace` token above every `SectionHeader`.
- [Medium] Needs you's subtitle is cut at 1x ("A few steps so bank messages add the…"). Fix: shorter copy or 2 lines.
- [Low] "Plan your month" is ember text on an ember wash inside an ember-washed hero. Fix: title in ink, ember on the chevron only.

**Transactions** (`lib/features/activity/`)
- [High] The kind switch at 1x: "Spent", "Income" and "Moved" sit about 10 dp apart with no segment edges, so they read as one phrase. Fix: equal-width segments with 12 dp or more of inner padding, or switch to the pill sooner.
- [High] The info line never wraps. At 2x, filter and recent chips are cut off under the pinned Clear, and the resting line ends "Decem…". Fix: above 1.3x, one summary chip ("2 filters ×"), or a horizontal scroll that ends before Clear.
- [Medium] The search summary "2 results · ₹329 spent" leaves out the ₹5,710 received in the same list. Fix: "2 results · ₹329 spent · ₹5,710 in".
- [Medium] SMS and notification source glyphs are the only cue for where a row came from, and at 2x the glyph wraps onto its own line (`ledger_row.dart:105`). Fix: a non-breaking `WidgetSpan` and a semantics label.
- [Medium] With filters on, the ink-filled Filters button, a "2" badge and two ink chips all say the same thing. Fix: keep the chips only.
- [Medium] The capture log's empty state, "Bank messages that pass the on-device filter…", is jargon with no action. Fix: plain words plus a "Check capture" button.
- [Low] The review count shows twice: a dock badge and a peach "5" disc in the card.

**Plan** (`lib/features/plan/`)
- [High] Two link colours on one screen: teal "How this is worked out" (`plan_hero.dart:86`) beside ember links (P4).
- [High] Wants is `RowColors.amber`, the warning colour (`plan_look.dart:11`), with Needs indigo and Saved green. Fix: one ramp for the buckets (see K4); amber only for warnings.
- [Medium] The four tiles differ: Budgets about 163 dp with a figure, ring and green wash; the others about 130 dp with an icon and caption. They become chevron rows only at 2x. Fix: one tile height and shape (a title plus one live figure), with a chevron at every size.
- [Medium] "Rough: 4 payments waiting in Review (₹3,450) aren't counted yet": jargon, with the meaning carried by an amber dot. The strings are in `core/plan_text.dart:73-90` and pinned to the web. Fix: "Not counted yet: 4 payments (₹3,450) waiting in Review", in both apps.
- [Medium] At 2x, "December 2026" wraps between the arrows and the link chevron drifts to the edge. Fix: "Dec 2026" at large text; keep the chevron inline.
- [Low] The section heading "Money" says nothing. Fix: "Tools", or drop it.

**Accounts** (`lib/features/accounts/`)
- [High] Two "+" buttons with different meanings: the top bar's "Add account" beside the dock's New entry. Fix: remove the top-bar "+"; the "Add an account" and "Add a card" rows already exist.
- [High] Every account shows twice: in the list, then in the wallet with a detail card. Fix: keep one (see L5).
- [Medium] The wallet draws a chip and contactless glyph on a savings account (also on Home and in the account sheet preview). Fix: the chip only on cards; no contactless glyph.
- [Medium] At 2x, the action row "Transfer / Edit / Archive" wraps, and Archive shares Transfer's ember. Fix: labelled icon buttons, with Archive neutral.
- [Low] The "Credit cards" row repeats the cards just above it. Fix: a "See all cards" link in the group header.

## Pushed screens

**Review** (`lib/features/review/review_screen.dart`)
- C3: "26 Septembe / r".
- [Medium] The only instructions are gestures in an ink3 footnote, and rows show no Confirm control. Fix: a 48 dp check button per row, with swipe kept as a shortcut.
- [Medium] At 2x, the Needs review / Couldn't match control stacks into two rows that look like list items. Fix: one row, labels on 2 lines.
- [Low] Pink gradient avatars, the loudest colour on the screen; the amber "Notification · verify" pill. Fix: quiet avatar; "From a notification".

**Weekly recap** (`lib/features/weekly_review/weekly_review_screen.dart`)
- [High] "₹100 left" is amber `#B86E00` at 15/600, 3.99:1 (line 544); the same root cause as C1.
- [Medium] Top categories: the amounts float mid-row and "67%" sits orphaned under the bar's start. Fix: amount trailing and end-aligned, with the % beside it.
- [Medium] "Days over your daily limit": a big red "2" plus a sentence that repeats the heading. Fix: one row, "2 of 7 days over your ₹X daily limit".
- [Medium] When settings fail to load, the Weekly limit section disappears silently (lines 130-154), and this is the only place to set it. Fix: an inline error with Retry.
- [Medium] The round back button and the round previous-week button are identical and 48 dp apart. Fix: plain chevrons for weeks, labelled "Previous week" and "Next week".
- [Medium] At 2x the four headings each wrap. Fix: shorter headings ("Over the daily limit", "Near the limit").

**Budgets** (`lib/features/budgets/`)
- [High] At 2x, "Left this month" touches the ring and the figure fills it. Fix: P1.
- [Medium] Plan says "₹993 a day for 12 days" and Budgets says "₹181 a day for 16 more days" in the same month. Check the day count in `plan_text.dart` against the fixture.
- [Medium] Each slab has three colour signals: a purple chip, a red bar and a pink corner wash. Fix: a neutral chip and no wash; the bar carries the state.
- [Low] With the split on but one group only, the group header repeats the hero total. Fix: hide it.

**Bills** (`lib/features/recurring/`)
- [High] At 2x, the amount column takes half the row, so "Every / month · / next 22 / Dec" wraps word by word. `FittedBox` shrinks "₹15,000.00" below "₹999.00". Fix: stack the amount under the title at large text, with no scale-down.
- [Medium] A Paused row looks active and still shows "next 5 Jan 2027". Fix: dim it and say "Paused".
- [Medium] "Waits for you" / "Adds itself" are unclear. Fix: "You confirm it" / "Added automatically".
- [Low] The title "Bills" lists Salary. Fix: "Bills and income", or "Recurring".

**Trends** (`lib/features/trends/`)
- [High] Past months are grey only, but the legend shows four colours, so it can't be read against five of six bars. Fix: the same ramp on every bar, with the selected month at full strength and the others at 40%.
- [Medium] "1 Nov – 28 Nov (so far, 11 days left)": November has 30 days. Check `trends_text.dart` against the fixture.
- [Medium] The amount columns don't line up: category amounts end at about 296 dp, the header at 358, and payee amounts float mid-card. Fix: end-align every amount to the card's padding.
- [Medium] Category dots encode the bucket by colour alone. Fix: a "Need" / "Want" word, or drop the dots.
- [Low] "−₹200 (refunds)". Fix: "₹200 refunded". The "Came in" marks are 1 px and nearly invisible.

**Credit cards and card detail** (`lib/features/credit_cards/`)
- [High] The 36% ring beside the ₹58,500 total is only Axis's limit used. Fix: label it per card, or show it only on each card.
- [Medium] Two cards, two layouts (the due pill on its own line vs inline). Fix: one layout.
- [Medium] Card detail repeats the name three times and the amount owed twice, with half-width card art floating left. Fix: drop the card art or the hero figure.
- [Medium] "Limit: Add the limit on the account" is an instruction styled as a value, and the due-day banner sends you to a quiet grey "Edit card". Fix: P6, with tappable rows.

**Notifications** (`lib/features/notifications/notifications_screen.dart`)
- [Medium] Read and unread differ only by title weight and colour (1.3:1 apart) plus a 6 dp dot. Fix: a `card2` fill or a leading dot for unread rows.
- [Medium] Four text styles per row, and the body is an instruction ("Tap to add it or skip it."). Fix: merge the amount into the body ("₹15,000 due tomorrow").
- [Low] The ••• menu holds only "Delete". Fix: add "Mark as unread", or use a swipe.

## Settings

**Settings** (`lib/features/settings/settings_screen.dart`)
- [Medium] One failure shows two messages and two retries in different words (`preference_rows.dart:63-67`, `settings_screen.dart:208`). Fix: one message with Retry.
- [Medium] Five one-row groups each with a header (L3). Sign out is red like Delete account (P4).
- [Low] At 2x the server hostname breaks mid-word. The privacy footer is 7 lines of 13 sp ink3. Fix: break only at dots; shorten the footer to 2 lines.

**Notifications settings** (`notification_settings_screen.dart`)
- [High] Every kind's subtitle and the blocked and off reasons are cut at 1x (P2).
- [Medium] With phone notifications Off or Blocked, Quiet hours and Show amounts stay live, though they only affect phone notifications. Fix: hide or disable them.
- [Medium] The Show amounts card has no header and sits 8 dp under Quiet hours. Fix: its own header or more space.
- [Low] Row height jumps 5 dp between the blocked state and on/off (switch rows about 65, chevron rows 53). Fix: one `minHeight` for both.

**Bank SMS / notification capture explainers** (`rationale_screen.dart`)
- [Medium] The 72 dp tile is white on `#34C759`, about 2.2:1, under 3:1 for a graphic. Fix: a neutral tile, or none.
- [Low] The headline is a full sentence with a period. At 2x the Continue button sits on the bottom edge.

**Bank messages** (`bank_messages_screen.dart`)
- [Medium] "Capture is off" sits above "All sent · tap to send now": two status lines that seem to disagree. Fix: when capture is off, one call to action and hide the Status group.
- [Medium] "tap to send now" is an instruction inside a subtitle, and the sync icon isn't its own button. Fix: a "Send now" text button.
- [Low] "26/9/2026". Fix: `d MMM`.

**Bank apps** (`bank_apps_screen.dart`)
- [High] At 2x the letter avatars spill out of their circles (`rows.dart:243-248`). Fix: P1.
- [Medium] Only selected rows show a mark, so there's no sign the list is multi-select. Fix: a checkbox on every row.
- [Medium] At 2x "Done" is bigger than the title, and it's unclear whether X discards the picks. Fix: cap both actions at the title's scale; one clear exit.
- [Low] Package ids as subtitles (`com.snapwork.hdfc`). Fix: drop them.

**Extra SMS senders** (`sender_allowlist_screen.dart`)
- [Medium] Remove is swipe-only. Fix: a trailing remove button.
- [Low] The add button is a grey glyph inside the field; a security warning sits in a 13 sp ink3 footer. Fix: a visible "Add" button; the warning in ink2 in the switch subtitle.

**Categories and category sheet** (`categories_screen.dart`)
- [Medium] Two selection styles in one sheet (Kind vs Counts as), and no "Not sorted" choice. Fix: one segmented style and a fourth segment.
- [Medium] Icon chips are 44 dp (P8), and TalkBack reads their raw keys ("utensils"). Colour swatches are colour only, with no "No colour" option and no check on the selected one. Fix: 48 dp, human labels, a "None" swatch and a check mark.
- [Low] Archive is red though it can be undone; the bucket isn't shown on the row; 56 dp gap between groups vs 24 elsewhere.

**Keep capture running** (`battery_screen.dart`)
- [High] At 2x the step numbers spill out of their 26 dp discs (`:93-94`), and "Open battery settings" wraps left-aligned and is clipped at the bottom. Fix: P1; centre the button text and let it grow.
- [Medium] "Battery optimisation: On" in amber, where "On" is the bad state (P4). Fix: "Battery saver limits Trace".

**Check capture** (`check_capture_screen.dart`)
- [High] The banner says "2 things stop capture", but three rows look the same. The optional battery item is styled like the required ones (`:157-158` vs `:181-184`). Fix: required problems get an error glyph and "Fix"; optional ones go neutral, or into a "Could be better" group.
- [Medium] The fix action is joined to the subtitle with `\n`, then cut to one line, so it never shows (`:182`). Fix: a trailing button.

**Unmatched messages** (`unmatched_messages_screen.dart`)
- [Low] The 4-line intro in 13 sp ink3 uses "format" twice. Fix: one line; the masking note beside Share. Only the empty state was drawn.

**Spend limit and delete account sheets** (`spend_limit_sheet.dart`, `delete_account_sheet.dart`)
- [Medium] The amount input shows "5000" with no grouping. Fix: an Indian-grouping input formatter in `HeroAmountField`.
- [Medium] Delete account's final button is black, while the paragraph above it is all red (P5).
- [Low] Removing a limit needs an empty field first. Fix: a visible "Remove limit" button.

## Sheets

**New entry and edit** (`add_transaction_sheet.dart`, `txn_entry_panel.dart`): C4, plus:
- [Medium] The whole panel turns red for Spent and green for Received. Fix: neutral panel; tint the selected segment only.
- [Medium] Every category tile has the same grey tag glyph, so the 12 sp label is the only cue. Fix: the real category icons (fixture), or a letter fallback.
- [Medium] Placeholders "What was it for? (optional)" and "Paid to? (optional)" are wordy and get cut at 2x. Fix: "Note" / "Payee" / "From".
- [Low] Edit shows "-₹250" with an ASCII hyphen in `AmountHero` while lists use U+2212. "From whom?" uses a storefront icon.

**Receipt** (`ledger_detail_sheet.dart`, `ledger_receipt_parts.dart`)
- [Medium] The spent figure is ink here but red in every list (`:70`). Fix: one rule for both.
- [Medium] The header icons and chevrons don't grow (P1); "Add again" is icon-only. Fix: P1, and check its tooltip and semantics.
- [Medium] Menu: "Copy reference 0190abcd" is jargon. Fix: "Copy ID", with the id on a second line.
- [High] Delete asks first and also offers Undo (P5).

**Review payment** (`txn_review_sheet.dart`, `txn_form.dart`, `message_preview.dart`)
- [High] "Debit / Credit" (`txn_form.dart:336`) while the rest of the app says Spent / Received. Fix: Spent / Received.
- [High] "The message is not on this phone any more…" sits right above the footer "Kept on this phone only…" (`message_preview.dart:20,27`). Fix: hide the footer when the text is gone.
- [Medium] "Remove" reads as a heading, and Not mine / Duplicate sit under the pinned button. Fix: one red "Remove…" row above the fold, or a ••• menu.

**Couldn't match** (`capture_resolve_sheet.dart`)
- [Medium] Subheads start at about 20 dp while rows start at 32 (line 300). Fix: the `GroupedSection` header inset.
- [Medium] "No account matches these digits" doesn't say what to do. Fix: "Pick one below or add the digits to an account."
- [Low] The title names the problem, not the task ("Add this payment"). The same wallet glyph is used for bank and card. The raw lowercase merchant "swiggy".

**Filters** (`filter_sheet.dart`): C3, plus:
- [Medium] Reset and Apply look the same. Fix: Apply strong.
- [Medium] About 8 dp between chips sideways but about 20 dp between rows, so the rows look like separate groups. Fix: 40 dp chips with `runSpacing: AppSpace.s`.
- [Low] The sheet title repeats its own single section label ("Dates" / "Date").

**Month sheet** (`month_sheet.dart`)
- [High] "Spent ₹0" in the stats row next to "Spent this month ₹26,741" in the card below, from two sources (`stats.expense` vs `byCategory`). Fix: one source, plus a test that they agree.
- [Medium] Every account row has the same blue wallet icon (line 101). Fix: `accountIcon(type)`.

**Finish setup** (`finish_setup_sheet.dart`)
- [Medium] "Close" and "Hide" sit side by side, and Hide removes the Home row for good. Fix: one Close; "Don't show again" as a quiet row at the bottom.
- [Low] Done and to-do steps are mixed together. Fix: to-do first.

**Plan your month and How this is worked out** (`plan_setup_sheet.dart`, `breakdown_sheet.dart`)
- [Medium] "Done" is the leading action (`breakdown_sheet.dart:41`), against the sheet rule. Fix: trailing.
- [Medium] Sub-lines are indented 12 dp further because the "−" sits in the label. Fix: the sign on the amount.
- [Medium] "Bills still due: Netflix 15 Dec" against a 16 Dec clock, while Bills says 17 Dec. Check `plan_text` against the fixture.
- Plan your month showed only its skeleton (fixture gap); not audited.

**Budget sheets** (`budget_sheet.dart`)
- [High] "80%" breaks to "80 / %" in the 64 dp ring at 2x (`:529-534`). Fix: drop the ring, since the slider already shows the value.
- [Medium] Edit: the input "5000" with no grouping, next to the helper "That is ₹4,000.00 of ₹5,000.00." Fix: group the input; whole rupees; no period.
- [Medium] "Groceries" is shrunk by `FittedBox` (`:724`). "The category cannot change" is a negative note. "Active: Off pauses alerts" doesn't say whether the budget still counts.

**Bill sheets** (`recurring_sheet.dart`)
- [High] At 2x, the repeat picker becomes a clipped vertical stack under the pinned button. Fix: a dropdown at large text.
- [Medium] The selected "Spent" is a pink fill with red text, so the default reads as an error. Fix: neutral selection.
- [Medium] Category choices are three identical tag icons. Fix: reuse `CategoryTile`.
- [Low] "New recurring" / "Edit recurring" don't match the Bills screen. Fix: "New bill" / "Edit bill".

**Account sheets** (`account_sheet.dart`, `account_sheet_fields.dart`)
- [High] Edit card: the label "Amount you owed when you added it" contradicts its helper "What's on your card today…" (`:227-228`). Fix: one meaning.
- [High] Edit: "HDFC Savings" shows Bank "Not listed". Fix: offer `guessInstitution` ("HDFC Bank? Tap to set").
- [Medium] Opening balance is empty while the card shows ₹1,23,456.00. Fix: prefill it, with the helper "What it held when you added it".
- [Medium] The preview card is a saturated iOS-blue gradient with a chip for a bank account. Fix: flat, in the chosen colour.
- [Medium] Opening "Edit card" leads to a sheet titled "Edit account" (`account_sheet.dart:288`). Fix: "Edit card".
- [Low] The fixed type is drawn as a tappable tile. Fix: a read-only row.

**Account order** (`account_order_sheet.dart`): C3 ("Orde / r"), plus:
- [Medium] Drag only, with no TalkBack move actions (P9).
- [Low] Only 2 of 3 accounts are listed (Axis missing; also in the account picker). Check whether this is the fixture or the sheet.

**Update sheet** (`lib/features/update/update_sheet.dart`)
- [Medium] Two exits: a header "Done" when nothing was done, and "Not now". Fix: one "Close". While downloading, say that the download continues.
- [Medium] The install note is jargon ("checks the file against a fingerprint from your server"). Fix: "Android will ask once to allow installs from Trace. The file is checked before it installs."
- [Medium] The app icon tile is a dark glyph on the brown gradient, about 2:1. Fix: neutral tile.

## Shared pieces

**Loading and error states** (`lib/shared/widgets/states.dart`, `screen_error.dart`)
- [Medium] Three Retry styles (P7). Inline errors are amber while the full-page error is grey, for the same event. Fix: neutral, one style.
- [Medium] The stale notice: Retry is indented about 13 dp off the text column, and padding is uneven (25 vs 14 dp).
- [Medium] On Plan, one failure is reported twice (the inline card plus the tile's "Couldn't load").
- [Low] Not found has no back button and words the state differently from the error copy. The crash copy says "not yours". Fix: back button when `canPop`; one phrasing.

**Dock** (`lib/shared/dock/`)
- [High] Icon-only tabs (P9).
- [Medium] The review badge is expense red (`dock_tab_button.dart:37`). Collapsed on Home, the review dot sits on the Home icon. Fix: ink badge; no dot on the pill.
- [Medium] At 2x the collapsed pill truncates to "Transactio…" with about 90 dp free. Fix: let `widthFor` use the room up to the + button.
- [Low] The + button has a heavy offset shadow, and rows show through the gap beside the dock. Fix: `AppShadows.sm` and a page-colour fade.

**Tablets and landscape** (`build/shots/adaptive_*`)
- [Medium] On tablets the side rail is centred vertically, at about 37% height. Fix: top-align it under the top bar.
- [Medium] Android tablet portrait: Home is one column about 1,200 dp wide, so amounts sit about 1,000 dp from their names. Fix: cap the content at about 720 dp, or use two columns as on iPad landscape.
- [Medium] In two-column layouts the column tops are 60 to 110 dp apart. Fix: same top.
- Accounts and iPad Transactions couldn't be judged (fixture gaps, see Coverage).

**Design system screen** (`lib/features/design_system/design_system_screen.dart`)
- [Medium] It leaves out tokens the screens actually use: `line`, `hero`, `fieldBorder`, `glassBorder`, `onWarningSurface`, and all the hero roles. At 2x hex codes and names split. Fix: add them; 2 swatch columns at large text.
- [Low] The `brand` comment at `tokens.dart:129` says "violet, blue, cyan" but the values are graphite to brown. The "warning" swatch is really `warningSurface`.

## Fixture and tooling gaps found while auditing
- **Pictures that can't be judged:** Plan your month (skeleton only), Settings (no settings fixture), all adaptive Accounts pictures (error), iPad Transactions (empty), `overview_month` (identical to `overview`, since nothing reads the month state), `dock_transactions_collapsed_*_1x` (not collapsed; titles overlap in dark).
- **Fixed in this pass:** two shot tests crashed because they asked for the deleted `Inter-Bold.ttf`. `tool/shots/audit_shots_test.dart` is new and draws every route and sheet.
- **`apps/mobile/CLAUDE.md`:** it names `tool/shots/shots_test.dart`, which doesn't exist. Point it at the shot tests that do.

## Craft notes

- **Point of view:** the Graphite palette with one ember accent and Bricolage figures is a real choice, not a template. The card art (metal and jewel-tone cards with a chip) is the one rendered object, and unslop says that suits a finance app. The craft is there; it's drowned out by chrome colour (K1 to K3).
- **The one thing to remember:** the week bars with the ember "today" bar. Make the ember mean only "today, now". The hero then carries the screen alone, with the figure in ink, the bars in neutral steps, and today in ember.
- **Remove one accessory:** the peach and teal hero washes. Nothing is lost without them, and the ember today bar gets its colour back.

## What works (keep)

- **The scale:** one type scale enforced by `test/typography_test.dart`, with the 12 sp floor, tabular figures everywhere, no italic, no uppercase tracked labels, and sentence case throughout.
- **Contrast:** every text token passes 4.5:1 except amber (C1). Light ink3 is 5.52:1 on a card and dark ink3 is 5.36:1.
- **Icons:** Lucide only, no emoji anywhere in the interface.
- **Money:** a real U+2212 minus and the same strings as the web (money golden).
- **States:** skeletons and loading states that don't shift, and reduce-motion support.
- **Dark mode:** a real dark theme with surface steps, hairlines and no shadows.
- **The hero figure:** the Home and Plan figures are clearly the biggest thing on their screens, which is correct.

## Platform notes

- **Android, not iOS:** take Apple's foundations (type scale logic, contrast, scaling, hierarchy) but not its components. Material 3 sizes stay: 48 dp targets, 16 sp body.
- **Text scaling:** Android 14+ scales non-linearly, so large sizes grow less than small ones at 200%. That softens T3 and L1 on a real phone, but the goldens show the linear worst case. Check both on a phone (qa-matrix row 328).
- **Hard-coded colours:** `RowColors` copies iOS colours into an Android app. Even setting the guideline aside, those hues look foreign next to the Graphite palette.

## Design direction (unslop)

- **Product:** a personal money tracker for India that reads bank messages on the phone and says how much is left to spend today.
- **Character:** calm, exact, a little warm.
- **World:** a well-kept passbook in the evening: graphite paper, ink figures, one lamp-warm mark.
- **Moments:** the Home hero, with today's figure and the week bars (ember today bar), and the wallet of account cards.
- **Signature:** the ember "today" mark, on the week chart, the month track tick and nowhere else.

## Order of work

1. **Data loss (C2):** sign in again and the waiting-entries dialog. A bug fix with tests, before any design work.
2. **Contrast (C1):** amber as text on the receipt and Weekly recap.
3. **2x text (C3, C4, P1):** the `SheetHeader` and `DayHeader` title rule, the New entry keypad, then the icon and ring scaling helper.
4. **The hierarchy (T1, T2, T3):** weights, the two heading roles, the Home title and how far titles grow. This is the hierarchy fix the owner asked for. It's mostly in the theme, so one agent.
5. **Shared widgets (P2, P3, P8, P10, P5):** 2-line subtitles, groups on sheets, 48 dp targets, the dialog theme, and the destructive-action rule.
6. **Colour (K1, K2, K3, K4, P4):** neutral icon chips, no washes or glows, links in ink, and one meaning per colour.
7. **Formats and greys (T4 to T7, P7):** money format, tracking, the two greys, row size, then one stepper, one Retry style and one date format.
8. **Per screen:** the rest of Part 3, a feature folder per agent.
9. **Before the next audit:** fix the fixture gaps. Then redraw the goldens and the audit pictures, run `typography_test`, `contrast_test` and the no-shift tests, and check on the phone (qa-matrix 328 to 332).

Credits: unslop by Damir Sokolovsky (@heydamir), CC BY 4.0. Apple guideline citations come from the apple-design skill's copy of the HIG.
