# Android app design audit (v0.35.0)

Date: 2026-12-16. Scope: the whole Flutter Android app (`apps/mobile`), with the typography hierarchy first, as the owner asked. Audit only: no code changed.

Method: two skills together.
- **apple-design** (Apple Human Interface Guidelines, five lenses). Trace is Android-only, so only Apple's principles and foundations apply (accessibility, typography, colour, layout, motion, writing), not iOS conventions. Material 3 stands in for platform conventions. Citations name the HIG page and heading, for example `typography.md › Conveying hierarchy`.
- **unslop** (signs of generated-looking UI, then a design direction).

Evidence:
- the 104 screen pictures in `apps/mobile/test/goldens/screens/` (1x and 2x text, light and dark; 12 screens looked at closely)
- `lib/theme/app_theme.dart`, `lib/theme/tokens.dart` and the shared widgets
- contrast computed from the token hex values

Not checked: a real phone, motion feel, TalkBack order.

## Summary

**Rating: Needs work.** No screen is broken. The type scale is now one enforced scale (34/24/20/17/16/15/13/12, a 12 sp floor, tabular figures). Almost every text pair passes contrast.

The hierarchy still reads flat. Four things cause it:
1. **Weight, not size, carries the hierarchy.** Almost every heading, link, label and figure is semibold (600), so nothing leads.
2. **Section headings have four styles.** The same level of heading is drawn in four ways on different screens.
3. **The page title is heavy and starts with a greeting.** Bricolage 34/700 on Home reads "Hi, Amegh", and the title doubles in size at 2x text.
4. **Colour is spent on the chrome, not the content:**
   - 10 hard-coded iOS system hues on icon chips
   - orange links in every card
   - peach, teal and red washes on cards
   - gradient avatars

**Thesis of the app:** "how much can I spend today". Home's hero figure and Plan's "Left to spend" carry it.

**Signature:** the ember bar that marks today in the week chart. It is the one element the app could be remembered by, but the ember is also used for every link, so it doesn't stand out.

## Critical

### C1. Amber text fails contrast (3.99:1)
- **What:** the amber token `#B86E00` on a white card measures **3.99:1**. It is used as 13 sp text for the "waiting" line on the transaction receipt (`lib/features/activity/ledger_receipt_parts.dart:85`).
- **Why:** `accessibility.md` and `color.md › Inclusive color` say text up to 17 pt needs 4.5:1. `test/contrast_test.dart` doesn't cover `amber` used as text.
- **Fix:** use `onWarningSurface` (`#6B4A00`) for text, or a darker amber. `#9A5C00` on white is 5.38:1. Keep `amber` for icons and bars only. Add amber-as-text to the contrast test, or ban `color: c.amber` on `Text`.

## Improvements

### Typography

#### T1. Weight carries the hierarchy, so nothing leads (High)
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

#### T5. Negative tracking makes the sign touch the figure (Medium)
**What:** `MoneySize.display` is 40 sp with −1.0 tracking and `home` is 56 with −1.4. On the receipt, `−₹250.00` is set so tight that the minus touches the ₹ (`transaction_sheet_light_1x.png`).

**Why:** `typography.md › If necessary, adjust tracking`: tracking follows the type's own optical design. Bricolage Display is already tight.

**Fix:**
- **Tracking:** halve it: `home` −0.7, `hero` −0.6, `display` −0.5, `large` −0.3.
- **Signs:** render the sign as its own span with +1 tracking, or put a thin space (U+2009) between the sign and ₹. Do this only in display sizes; rows already read fine.

#### T6. Two greys that read as one (Medium)
**What:** `bodySmall` (13/400 ink3) is used 174 times and `bodyMedium` (15/400 ink2) 87 times, so most secondary text is small and grey. ink2 and ink3 differ by only **1.34:1** in light and **1.31:1** in dark. Most people can't tell the two roles apart, so "secondary" and "muted" collapse into one grey, and with it a level of hierarchy.

**Why:** unslop Color pass: three text roles, primary, secondary and muted, and they must read apart. `dark-mode.md › Text`: primary, secondary and tertiary label colours exist to be told apart.

**Fix:** pick one of these:
- **Two roles only:** ink for content, ink2 for everything secondary. Retire ink3 as a text colour and keep it for placeholders and disabled.
- **Keep three:** spread them further apart by darkening ink2. Light ink2 `#3F3F45` against the current ink3 `#686870` gives 1.89:1, and ink3 stays 5.01:1 on bg. Do the same in dark, and measure both with `test/contrast_test.dart`.

The first is simpler and suits a calm app.

#### T7. Rows are a size smaller than the content around them (Medium, judgment)
**What:**
- **Rows:** title 15/500, amount 15/600, meta 13.
- **Around them:** 20 sp section titles above the lists and a 17 sp body in sheets.
- **Effect:** the rows, the app's main content, are the second-smallest text on screen. At 1x, `transactions_light_1x.png` reads small next to the header controls.

**Why:** `typography.md › Ensuring legibility` gives 17 pt as the iOS default. Material 3's body is 16 sp. Calling 15 sp "too small" is judgment for an Android app, not a rule.

**Fix:** set row title and amount to 16 (`bodyLarge` / `MoneySize.row` at 16/500), and keep meta at 13 in ink2 (T6). Check `no_shift` tests, since row height grows by about 2 dp.

#### T8. Smaller type issues (Low)
- **Weekly recap's "2 days went over":** the 2 is a large red bold numeral beside 15 sp text. This is decoration, not hierarchy. Make it `MoneySize.medium` in ink, with the sentence in body.
- **Weekly recap's top categories:** the percent labels (67%, 33%) sit under the bars at 12 sp, left-aligned and away from the bar ends. Move them to the right of the label line, like the amount.
- **Trends "By category":** the column header "usual (5 months)" floats above the rows with no alignment to the "usual ₹15,000" column under it. Align it to that column, or drop it and keep "usual" in each row.

### Colour and chrome (unslop)

#### K1. Ten hard-coded iOS hues on icon chips (High)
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
**What:** orange 16/600 links appear on almost every card: See all (×2 on Home), Plan your month, Add an account, Add a card, Change split, Edit budgets, Sort these, Confirm all, Add. Plan alone has five orange text actions.

**Why:** unslop Color pass: one accent, used rarely, for the primary action, the selection or the one number that matters. `color.md › Best practices`, one colour one meaning: the ember means "today" in the chart and "tap me" everywhere else.

**Fix:** text links in ink at 500 with a trailing chevron where they navigate ("See all ›"). Keep the ember for the one primary action per screen and the today mark. "Confirm all" on Review is that screen's primary action and can keep it.

#### K4. Chart colours outside the palette (Medium)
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

1. **C1** amber contrast. One token use and a test.
2. **T1, T2, T3:** weights, the two heading roles, the Home title and title scaling. This is the hierarchy fix the owner asked for, and mostly theme-level, so one agent.
3. **K1, K2, K3:** neutral icon chips, no washes or glows, links in ink. Theme plus shared widgets.
4. **T4, T5, T6, T7:** money format rule, tracking, the two greys, row size.
5. **L1 to L5, K4, W1, T8:** per screen, in feature folders.
6. Redraw the 104 goldens, run `test/typography_test.dart`, `contrast_test.dart` and the no-shift tests, then check on the phone (qa-matrix 328, 329).

Credits: unslop by Damir Sokolovsky (@heydamir), CC BY 4.0. Apple guideline citations come from the apple-design skill's copy of the HIG.
