# Mobile spacing and type audit (Android app)

Date: 2026-12-17. Scope: spacing, padding, margins, rhythm and type hierarchy of `apps/mobile`, every route and sheet in `apps/mobile/build/shots/audit/` (light 1x for all 72 screens, 2x for the tight ones). Measurements are in dp, taken from the 1x pictures (390 dp wide, 1 px = 1 dp) with a script that finds the visible edge of every block (glyph or card edge, not the layout box). "Gap" means the visible space between two blocks. Read-only audit: no code was changed.

Not covered again here (planned elsewhere): L1 account cards at 2x, L2/P7 month steppers, Retry styles and date formats, L3 one-row Settings groups, L4 the All/Spent/Income/Moved control, L5 accounts shown twice, P6 missing data as data, P9 icon-only dock, W1 copy.

In flight: the working tree (uncommitted, `lib/features/home/home_screen.dart`) already moves Home's "Updated just now" line to the foot of the page. The pictures predate it; the finding is kept below so the numbers are on record.

## Summary

Rating: 6 / 10. The token scale itself is sound (4 pt grid, 16 gutter, a sensible type ramp), and most cards sit on the 16 dp page edge. What lets it down is the layer just above the tokens: a few shared widgets add their own nudges (+4, −4, 14, 18, a 48 dp button inside a header), so the same relationship gets a different gap on every screen, and the eye reads that as "slightly off" without knowing why.

The five biggest problems:

1. Section header gaps depend on whether the header has a "See all" link. The link is a 48 dp `TextButton` that stretches the header row, so header-to-content is 23 dp with a link and 8 dp without (Home: Accounts and Latest transactions 23, Needs you 8). Gaps above sections run 29, 41 and 52 on the same page. (S1, High)
2. Three left edges for headings: 16 (cards, page title), 20 (big section headers and sheet field headings, from a hard-coded +4) and 32 (small group labels). The 20 dp edge lines up with nothing. (S2, High)
3. Rows have no single size. Icon chips come in 32, 36, 40, 44 and 48 dp; the icon-to-label gap is 12 or 14; row text starts at x = 78, 82, 84 or 88; row heights are 53, 60, 65, 68 or 69 dp. On Home two lists one above the other differ by 12 dp of chip and 10 dp of text edge. (S3, High)
4. Card inner padding has five values (14, 16, 18, 20, 24), so text inside neighbouring cards starts at x = 30, 32, 34, 36 or 40. (S4, Medium)
5. The top of every page wastes or misplaces space: tab roots spend a 52 dp row on the bell capsule alone, the title then sits 6 dp under it, Home's status line floated 33 dp below the title in a 48 dp reserved slot, and sheets have five different header layouts. (S5, S8, High)

## Part 1: app-wide system findings

### S1. Section header rhythm depends on the action link (High)

What. `SectionHeader` pads 24 above and 8 below the title (`lib/shared/widgets/section_widgets.dart:137`). When it has an `actionLabel` the row holds a `TextButton` whose minimum height is the theme's 48 dp tap target (`app_theme.dart`, `minTarget`), so the 25 dp title line is centred in 48 dp and gains about 11 dp above and below. Measured on Home (1x):

- hero card to "Accounts" title: 41; "Accounts" title to cards: 23
- account cards to "Latest transactions": 52 (the strip adds its own 12 dp bottom pad for the shadow, `home_screen.dart:276`); title to list: 23
- list to "Needs you": 29; "Needs you" title to list: 8

Same pattern elsewhere: Accounts "Accounts" header 30 above / 17 below; Plan "Tools" 27 / 12; Weekly recap, Trends and Bills headers (no link) 26 to 29 above / 8 below; Review's "26 September" label carries a "Confirm all" `TextButton` (`review_screen.dart:366-375`), so it sits 41 below the tabs and 24 above its first card, where every other group label is 8 to 10 above its card.

The result is that "Needs you" reads as belonging to the list above it, and Latest transactions floats.

Fix. Make the header row a fixed text height and let the link keep its 48 dp hit area outside the layout: wrap the action in a `SizedBox(height: <title line height>)` with `TextButton.styleFrom(minimumSize: Size(0, 0), tapTargetSize: MaterialTapTargetSize.shrinkWrap)` and give the hit area back with a transparent `Padding` + `GestureDetector`, or simply `OverflowBox`. Then the rule is one gap: 32 (`AppSpace.xl`) above a section title, 8 (`AppSpace.s`) between title and content, whether or not there is a link. Drop the 12 dp shadow pad under the account strip (`home_screen.dart:276`) or subtract it from the next header's top padding. Same fix for the "Confirm all" header in Review.

HIG (paraphrase): related things are grouped by space; the space inside a group must be clearly smaller than the space between groups, and the same relationship should get the same space everywhere.

### S2. Three heading edges, one of them arbitrary (High)

What. Page content and cards start at x = 16 (`AppSpace.gutter`). Headings start at:

- x = 20: `SectionHeader` (`section_widgets.dart:137`, `EdgeInsets.fromLTRB(4, ...)`) on Home, Plan, Accounts, Weekly recap, Trends, Bills, Budgets "Not sorted", month sheet "Where it went"/"Accounts"; and the account sheet's field headings "Type", "Bank", "Colour" (`account_sheet_fields.dart:78-86`, `AppSpace.xs` left) and the capture-resolve sheet's "Card bill payment" / "Add as transaction".
- x = 32: `GroupedSection` labels (`rows.dart:207`, gutter inside the gutter) on Settings, Bank messages, Notifications settings, Accounts "Money you have"/"Cards", Activity day headers, Review, pickers.

The 32 dp edge is the iOS inset-grouped convention (label lines up with the row content) and is fine. The 20 dp edge lines up with neither the card edge (16) nor the content inside it (32 to 40). It is the same "+4" nudge that also appears in `auth_layout.dart:30` and `:96` (`AppSpace.gutter + 4`), `plan_hero.dart:56`, `credit_cards_screen.dart:165, 424` and `weekly_review_screen.dart:419` (`AppSpace.l - 4`).

In the account sheet one block has three left edges: field heading 20, field box 16, helper text 36 (field `contentPadding` 16 + 4), and the card summary line "₹54,000 owed · ₹96,000 available" at 20.

Fix. Big section titles at x = 16: `SectionHeader` padding `EdgeInsets.fromLTRB(0, AppSpace.xl, 0, AppSpace.s)`. Small labels stay at card edge + 16 (x = 32) through `GroupedSection`. Sheet field headings use the `GroupedSection` label rule (x = 32 on a group, x = 16 over a bare field) through one shared widget instead of `_heading`. Helper text under fields: same left as the field text (`contentPadding` 16, so x = 32 on a 16 dp field), which is already right; only the summary line needs to join it.

HIG (paraphrase): keep margins consistent and align elements to a small number of edges, so the eye can scan down a page.

### S3. Rows: five chip sizes, two gaps, five heights (High)

What. Measured across lists:

- Chip size: 32 (`RowIcon.size`, `rows.dart:261`: Settings, Needs you, Accounts groups, Notifications, Bank messages, Finish setup), 36 (Settings > Categories, square), 40 (`TileIcon` default, `tiles.dart:11`: Budgets slabs, Review avatars, Plan tiles), 44 (`CategoryTile` default, `tiles.dart:50`: Activity, Home latest, Bills, Weekly recap), 48 (category grid in sheets), 52 (update sheet). `AppSizes` defines `tileSm` 36, `tile` 44, `tileLg` 64; 32 and 40 bypass it.
- Icon-to-label gap: 12 in `TxnRow` (`rows.dart:135`), 14 in `ListRow` (`rows.dart:408`, and `textInset` at `rows.dart:327`).
- Row text start: 78 (ListRow), 82 (Categories), 84 (Budgets, Review), 88 (TxnRow).
- Row height (hairline to hairline): 53 for a one-line `ListRow` (minHeight 52, `rows.dart:331`), 65 for the same row with a switch (Settings Appearance: Theme 53, the three switch rows 65; Bank messages 65 vs 53), 60 for Needs you, 68 to 69 for transactions.
- On Home, Latest transactions (44 chip, text x = 88, rows 69) sits directly above Needs you (32 chip, text x = 78, rows 60).

The switch row grows because the `Switch` keeps a 48 dp tap height plus the row's 8 + 8 vertical padding (`rows.dart:405`) = 64.

Fix. Two row kinds, each with one size:

- Settings / facts / pickers (`ListRow`): chip 36 (`AppSizes.tileSm`), gap 12 (`AppSpace.m`), text at card edge + 64, height 52 one-line and 64 two-line, a switch row 52 (vertical padding `AppSpace.xs` when the trailing widget is 48 tall, or `materialTapTargetSize: shrinkWrap` on the switch with the row itself as the tap target).
- Money rows (`TxnRow`, Bills, Budgets, Review, Weekly recap, Needs you on Home): chip 44 (`AppSizes.tile`), gap 12, text at card edge + 72, height 64 two-line.
- One shape per kind: round for both (Categories screen and Budgets currently use rounded squares; category tiles in sheets are round).
- Needs you moves to the money-row style so Home has one list language.

HIG (paraphrase): items of the same kind should look the same size wherever they appear; consistent row metrics let people compare lists at a glance.

### S4. Card inner padding: five values (Medium)

What. Inner padding (and where text starts on a 16 dp card):

- 14: `AppTile` (`rows.dart:64`), messages (`messages.dart:31, 85`), check capture (`check_capture_screen.dart:222`), review widgets (`review_widgets.dart:176`). Text at x = 30.
- 16: `Slab` default (`premium.dart:25`): Plan split card, Budgets slabs, Weekly recap groups. Text at x = 32.
- 18: `SectionCard` (`section_widgets.dart:50`). Text at x = 34.
- 20: Plan hero, Credit cards hero and cards, Weekly recap hero (`AppSpace.l - 4`). Text at x = 36.
- 24 left / 6 right: Home hero (`home_hero.dart:379`, `fromLTRB(AppSpace.l, AppSpace.m, 6, AppSpace.gutter)`), Accounts hero. Text at x = 40.

On Plan the hero (text x = 36) and the split card right under it (x = 32) disagree by 4 dp; on Home the hero (x = 40) sits over account cards (x = 32) and the transaction list (x = 88).

Fix. Two values only: every content card and group 16 (`AppSpace.gutter`) on all sides; hero cards 24 (`AppSpace.l`) left, right and top, 16 bottom (the `HeroCard` default, `premium.dart:602`), with no per-screen override. Remove `SectionCard`'s 18 and `AppTile`'s 14 defaults.

Nested radius. Hero 32 (`AppRadii.xl`) with 24 padding gives a concentric inner radius of 8; the "Plan your month" row inside it uses 18 (`home_hero_parts.dart:182`), so its corners look rounder than the card's. Use `AppRadii.sm` 12 there (close to concentric, still soft). Cards at 26 with 16 padding: inner fills (budgets bar tracks, the Plan "Rough" note) at 12 are fine.

### S5. Page top: the bar row and the title (High)

What. `LargeTitleScaffold` reserves a 52 dp bar (`large_title_scaffold.dart:59`, `barHeight`) and puts the large title under it with 8 dp below (`:125`). Measured:

- Tab roots: the bell + avatar capsule (y 8 to 51) is the only thing in that row, so the left 270 dp of a 52 dp band is empty, and the title glyphs start at y 57 to 59, only 6 to 8 dp under the capsule. It reads as a crowded corner over an empty strip.
- Pushed pages: the round back button sits at y 2 to 48 and the title 9 dp under it, so back button and title touch visually (Bills, Review, Settings, Trends).
- Title to first content: 15 (Transactions, Review, Trends, Accounts), 10 (Budgets month stepper), 23 (Settings), 31 (Plan, stepper text), 42 (Bills: a `SizedBox(AppSpace.l)` at `recurring_screen.dart:115` plus the section header's own 24), 9 (Unmatched messages intro).
- Home: "Updated just now" 33 dp below the title glyphs (bottom of "Home" at y 82, line at y 116), then 17 dp to the hero. Cause: a status slot always laid out 48 dp tall (two lines, the Retry button's height) above the hero. Fixed in the working tree by moving it to the foot.
- Unmatched messages: the intro paragraph is padded by the gutter inside the page gutter (`unmatched_messages_screen.dart:78`), so it starts at x = 32 under a title at x = 16.
- A third top bar exists: Check capture, Bank apps, Extra SMS senders, Keep capture running and both rationale screens use a close X with a small centred 17 sp title and no large title. That is fine for modal flows, but Check capture and Keep capture running are reached by push from Bank messages, where the back pattern is expected.

Fix.

- Tab roots: put the capsule on the title row, vertically centred on the title's cap height (as Photos and App Store put the account button beside the large title). Saves 52 dp on all four tabs and removes the empty strip. Pushed pages keep the back button in the bar row.
- Title to first content: one value, 16 (`AppSpace.gutter`), for every page; a section header right under the title uses 16 instead of its usual 32 top.
- Pushed pages: 12 dp (`AppSpace.m`) between the back button and the title glyphs (bar 52 then title top padding 4), or shrink the round back to 40 inside a 48 tap area.
- Remove the doubled gutters (Unmatched intro, Bills top spacer).
- Use the pushed large-title layout for Check capture and Keep capture running, keep close X only for the true modal flows (rationale, pickers with Done).

HIG (paraphrase): a large title anchors the page; controls in the bar should not compete with it, and the first content should follow it at a consistent distance.

### S6. Type hierarchy: two levels too close, one missing (Medium)

What. Theme ramp (`app_theme.dart:154-172`): page title 34/600, `headlineSmall` 24/600 (sheet titles), `titleLarge` 20/500 (section header), `titleMedium` 17/500, `titleSmall` 15/500, `bodyLarge` 16/400 (row title at 500 via `rowTitleStyle`), `bodyMedium` 15, `bodySmall` 13/400 ink3 (secondary), `labelMedium` 13/500 ink2 (group labels and day headers), `labelSmall` 12.

- Section header (20/500) and row title (16/500) differ by 4 sp at the same weight. On Home "Accounts" over "HDFC Savings" and "Latest transactions" over "Eva Novak" look like one level. The page title jumps straight from 34 to 20, so pages have no visible second level.
- Group label (13/500 ink2) and row subtitle (13/400 ink3) are the same size; "You", "Plan & money" in Settings read like stray subtitles, especially as they sit only 8 dp from their card.
- Inside cards, the eyebrow ("Spent this week", "Left to spend this month", "Net worth") is 13 to 15 sp while card titles in the Plan split card ("Needs, wants, savings") and Weekly recap card rows are 15 to 16 sp: the eyebrow is sometimes smaller, sometimes the same as the title next to it.
- Sheets title at 24 sp (Bricolage) is larger than a page's section header (20) but smaller than the page title; that is fine. But three sheets fall back to a left-aligned title on its own row at 100% text (Finish setup, How this is worked out, My own daily amount), because `SheetHeader` reserves 96 dp a side for any action that is not a `SheetAction` (`sheets.dart:229-232`) and the title no longer fits; their titles then sit 38 dp lower than on every other sheet.
- Title to subtitle line spacing is tight and consistent in rows (2 dp, `rows.dart:146, 379`), good. On hero cards the figure-to-subtitle gap varies: Home 20, Plan 16, Accounts 12, Weekly 18.
- Many raw `SizedBox` numbers sit between text lines: `2` (41 uses), `6` (18), `14` (12), `10` (7), mostly inside heroes (`home_hero.dart` has 19 raw values).

Fix.

- Section header to 22/500 with -0.2 tracking (`titleLarge`), and 32 above it (S1): size plus space make the second level.
- Group labels stay 13/500 but ink2 vs subtitle ink3 is the only difference; add 4 dp more above (28 total) or use 13/600 to separate them from row text. Keep sentence case.
- Card eyebrow: one style, `labelMedium` 13/500 ink2, everywhere; card titles 17/500 (`titleMedium`).
- Hero: figure to subtitle 8 (`AppSpace.s`), subtitle to next block 16 (`AppSpace.gutter`).
- `SheetHeader`: measure a non-`SheetAction` widget too, or make Close/Hide/Done `SheetAction`s, so these titles centre like the rest.

HIG (paraphrase): build hierarchy with a few distinct sizes and weights; adjacent levels should differ enough to tell apart at a glance, and size should not be the only signal when space can help.

### S7. Gaps between sibling cards (Medium)

What. Siblings in one section: Review standalone rows 6 to 8 (`AppSpace.rowGap`), Budgets slabs 10 to 11, Plan tiles 12 across and 11 down, Plan hero to split card 12, Credit cards 12, Activity review card to controls 12, Accounts groups 9 (label) to 25 (next group).

Fix. One sibling gap for cards: 12 (`AppSpace.m`); 8 (`AppSpace.rowGap`) only for standalone rows. Plan's grid becomes 12 x 12.

### S8. Sheets: five header layouts (High)

What. Grabber is consistent (36 x 5, 8 above, `sheets.dart:205-215`), content side margin is 16 everywhere, the pinned action sits 12 above the sheet's bottom edge plus the safe area (`sheets.dart:402`). The header is not consistent:

- Cancel left, centred title (most: entries, accounts, budgets, categories, recurring, review, delete account)
- Reset left, centred title, Apply right (filters)
- Centred title, Done right, nothing left (month sheet, update)
- Done left, large left title on its own row (breakdown), Close and Hide in a row with the title left-aligned under it (Finish setup), Cancel over a left title (My own daily amount)
- No actions, centred title (re-auth), and the receipt sheet's X plus icon buttons with no title

Other sheet notes: first content sits 16 to 20 dp under the header on most sheets but 25 on Filters and 39 on the account sheet (card preview); Filters chip rows are 20 apart vertically but 8 apart horizontally (wrap `runSpacing` looks loose, 8 to 10 would match); field groups in the account sheet are 12 apart but the "Type" block opens with 28 above.

Fix. One header: dismiss on the left (Cancel or Close), title centred, confirm on the right (Done, Save, Apply), 48 tall, content 16 (`AppSpace.gutter`) below. Action-only sheets (receipt) keep icons but in the same 48 dp row. Pinned action: 16 above, 16 below plus safe area (`AppSpace.gutter`, change `AppSpace.m` at `sheets.dart:402, 404`). Wrap spacing 8 for chips.

HIG (paraphrase): a sheet's top bar always puts cancel and confirm in the same places so people never hunt for them.

### S9. Two-column text in rows at 2x (Medium; partly 1x)

What. Where a row has a wide trailing part, the text column is squeezed instead of stacking:

- Bills (`recurring_row.dart`) at 1x: "Every month · next 23 / Dec" wraps; at 2x the text column is 2 words wide ("Every / month · / next 18 / Dec") and the amount is scaled down so amounts in one list have different sizes (−₹999.00 vs −₹15,000.00).
- Check capture: "Couldn't reach mon / ey.example.com" breaks inside a word at 1x; at 2x the trailing "Check again" takes half the row.
- Settings Email at 2x: "a@example.co / m"; Trends "Grocerie / s" at 2x; Battery: "Battery saver / limits Trace" at 1x because "May delay uploads" keeps its full width.

Fix. Use the `TxnRow` rule everywhere (stack the trailing part under the text past 1.3x, `rows.dart:130`), cap trailing values at 40% of the row (ListRow caps at 180 dp, `rows.dart:411`; Bills and check-capture rows do not), and never break inside a word (`softWrap` on whole words, ellipsis for emails and hosts).

### S10. Small things (Low)

- Dock clearance: `AppSpace.tabBarClearance` = 62 + 26 + 16 = 104 (`tokens.dart:477`), so the last card ends 16 dp above the dock's top. One section gap (24 to 32) would let the last row breathe; use `AppLayout.dockHeight + AppLayout.dockBottom + AppSpace.l`.
- Switch off state on `card2` groups (budget sheet "Carry over", recurring "Add it by itself", capture resolve "Paid my card bill"): the off track has the same fill as the group, so only the thumb dot shows.
- Category sheets: 8 colour swatches in 7 columns leave one orphan on a second row; use 8 columns at 36 dp or 4 x 2.
- Plan tiles: icon chip at x = 32 but text at x = 30 inside the same tile.
- Trends lists: right column values end at x = 296 / 337 instead of the 358 edge every other list uses; Top payees amounts float mid-row at x ≈ 200 to 255.
- Auth: gutter is 20 (`auth_layout.dart:30`), the guideline says 24 for full-screen pages (`docs/guidelines/design.md:177`), the tour uses 24.
- Section header "See all" when stacked at 2x starts at x = 29 (button padding 8), not under the title.

## Part 2: per screen

Home (`route__home`)
- Status line 33 below title, 48 dp slot (S5, fixed in working tree).
- Capsule row empty band 52 dp, title 6 dp under capsule (S5).
- Rhythm 41 / 52 / 29 above sections, 23 / 23 / 8 below headers (S1).
- Headers x = 20, cards x = 16, hero text x = 40, list text x = 88 / 78 (S2, S3, S4).
- Latest rows 69 dp with 44 chips vs Needs you 60 dp with 32 chips (S3).
- Hero week bars: `maxBar` 44 (`home_hero_parts.dart:112`) plus 18 dp above (`home_hero.dart:367`): with one day spent, three 4 dp stubs and four flat dashes leave a 60 dp band holding one bar. Draw a faint full-height track per day (like the past days' grey stubs but full height) or drop `maxBar` to 32 and the gap to 12.
- Hero padding 24 left / 6 right; the eye and chevron sit closer to the edge than the text (S4).
- "Plan your month" row radius 18 inside a 32 card with 24 padding (S4).

Transactions (`route__activity`)
- Title to review card 15, card to controls 12, controls to month line 25, month line to first day header 26, day header to card 9, card to next day 27. Inside-vs-between is right; the month line belongs with the controls (should be 8 to 12 below them, 24 above the first day).
- Day headers at x = 32, consistent with group labels. Good.
- Row text x = 88 vs Home Needs you 78 (S3).

Plan (`route__plan`)
- Hero text x = 36, split card x = 32 (S4). Hero to split 12, split to Tools 27, Tools to tiles 12, tiles 12 x 11 (S1, S7).
- Split card: "Change split" and "Edit budgets" links at x = 44 and 188, indented from the card text at 32 (button padding); align to 32.

Accounts (`route__accounts`)
- Mixed header levels on one page: 13 sp group labels at x = 33 and a 20 sp "Accounts" header at x = 20 (S2, S6; the duplication itself is L5).
- Group label to card 9 to 11, groups 25 to 29 apart. Change the order card 25 below.
- Wallet detail card: title at 18 from top, actions row ends 30 from bottom (button height); make it 16 / 16.

Accounts > Credit cards (`route__accounts_cards`)
- Hero and cards at 20 inner padding (S4); cards 12 apart (S7). Hero to first card 25.
- Card detail (`route__accounts_cards_acc2`): card art 120 tall at x = 16, then 25, then figure card, 24, notice, 24, button: one rhythm, good. Notice padding 16 left icon to text 28 dp (icon 20 + 8) vs InlineMessage 14 elsewhere (S4).

Budgets (`route__plan_budgets`)
- Stepper 10 dp under the title (S5). "Not sorted" header x = 20 with a dot, subtotal line at x = 38 (S2).
- Slabs 126 tall, 10 to 11 apart (S7); square 40 dp chips with text at x = 84 (S3).

Bills (`route__plan_recurring`)
- 42 dp from title to first header (S5). Rows: 44 chip, trailing amount top-aligned, date wraps at 1x and collapses at 2x (S9).
- "Waits for you" third line in ink3 at 13 sp: three text levels in one row, the date line and status could share one line.

Trends (`route__plan_trends`)
- Headers x = 20 (S2), 29 above / 8 below. Category and payee value columns off the right edge (S10).
- Chart card: legend squares 8 dp, legend text 13; the chart's "Came in" dashes sit 22 dp over the bars with no label nearby.

Weekly recap (`route__weekly-review`)
- The most even page: sections 26 to 28 apart, headers 8 above content. Only S2 (x = 20) and S4 (hero 20) apply.
- "Days over your daily limit" card: the "2" (17 sp) and sentence (15 sp) do not share a baseline style; make the number the row figure size.

Review (`route__review`)
- Date label 41 below the tabs and 24 above the first card (S1: the Confirm all button). Cards 6 apart (rowGap 8 minus shadow); amounts end at x = 360, 2 dp past every other list.
- Avatars 40 at x = 30 (S3).

Notifications (`route__notifications`)
- 32 dp chips at x = 32, text at x = 78, four text lines per row (title, body, amount, date) with 2 to 4 dp between them; the date at 12 sp reads as a fifth level. Combine date with the body line.
- Trailing "..." at the row top, chips centred on the first two lines: align both to the title line.

Settings (`route__settings`)
- Rows 53 vs switch rows 65 in the same group (S3).
- Profile card 108 tall with avatar 64; card to "You" label 33, label to card 10.
- "Sign out" row has no icon, so its text starts at x = 32 under labels at x = 78; give it the destructive centred style or an icon.
- Footer paragraph 13 sp at x = 32, version line centred: fine.

Settings sub-pages
- Bank messages: status line "Capture is off" at x = 16 with a dot, then 41 to "Capture" label (S5). Rows 53 / 65 (S3).
- Notifications settings: two-line switch rows 65 to 78; footers at x = 32 consistent.
- Categories: square 36 chips, text x = 82, gap 46 between the two groups (twice Settings' 28).
- Check capture: close X top bar on a pushed page (S5); words split (S9); summary banner 14 padding (S4).
- Bank apps, Extra SMS senders: search field 54 tall at x = 16; group label 24 below; fine.
- Keep capture running: one-row info card wraps the title (S9); numbered steps at x = 32 with text at 72, a fifth row style.
- Rationale SMS / notifications: centred 24 sp statement, list card, bottom button with 16 margins: consistent with each other.
- Unmatched messages: intro at x = 32 (S5).

Auth and tour
- Sign in / sign up: gutter 20 vs 24 rule (S10). Title "Welcome back." wraps after 160 dp although 350 dp are free; intentional line break or max width, check it is wanted. Label to field 8, field to next label 22: fine.
- Welcome: gutter 24, title 30 sp, body 15, dots 16 above the button: good.

Design system route: not audited for spacing (debug only).

Sheets
- New entry (spent / received / moved) and Edit transaction: header to amount panel 16, panel to kind switch 12, switch to categories 24, categories to payee 27, keypad keys 50 x 8 gaps, action 12 above the bottom. Category grid of three items leaves 146 dp empty above the keypad; fine as the keypad is anchored, but the payee field (54) is taller than keypad keys (50) and the From/To pickers (58): one control height, 52 or 56 (`AppSizes.button`).
- Account new / edit / card: three left edges (S2); "Bank" label shown twice (heading and floating label); 28 above each heading vs 12 between fields; colour row puts "Change" 36 dp from the swatch as a separate button.
- Account order: rows have no group card and the chip sits at x = 16 on the sheet edge, unlike every other picker (x = 32 inside a card).
- Account picker: filled 52 dp pill rows, labels x = 32, 24 between groups: fine.
- Budget new / edit: amount field, then category, then two different card styles (ring card on `card2`, settings card on `card2`), switch-off invisible (S10). "Delete budget" text 16 below Save.
- Capture resolve (both): 13 sp labels at x = 32 mixed with 15 sp labels at x = 20 (S2, S6); message box and groups share `card2`; fine otherwise.
- Category new / edit: two different segmented styles on one sheet family (filled grey with outline vs white thumb); icon grid 48 dp with 8 gap; colour orphan (S10).
- Delete account: body text at 16 sp directly under header; fields 54; action 16 margins: fine.
- Dialogs (delete, discard, push, send saves, sign out): 24 padding, title 20 / body 15, actions right; consistent.
- Filters (three): header layout Reset / Apply (S8); label to chips 18, chip rows 20 apart (S8).
- Finish setup: Close / Hide with the title below (S6, S8); check marks at x = 48 vs circles, rows 52 to 60.
- Institution picker: no gap between grabber and header (title at y 41), list 52 dp rows: good.
- Month sheet: title centred with only Done (S8); Income / Spent / Net at x = 32, "Where it went" at x = 20 (S2).
- Notifications menu, receipt menu: popovers at 16 padding, fine; receipt menu has a footnote "Changed 2 days ago" between actions.
- Breakdown: Done-left header (S8); card at 16 padding, two notes at x = 16 below it, chip buttons 48 tall: fine.
- Plan setup (skeleton shown): matches the rows it loads.
- Re-auth: title with no actions (S8); email line directly over the field label.
- Receipt (spent / received / moved): icon 48 square, title 17, figure 40, date 15; facts group rows 49 tall at x = 32 with values at x = 128. Good hierarchy; the only sheet whose facts use a two-column layout, which suits it.
- Recurring new / edit: amount, account picker 58, categories, payee 54, "Repeats every" field 54 wide x 54, segmented 44, dates group 53 rows: four control heights in one form (S3 / sheet note above).
- Spend limit (both): left title over Cancel (S8).
- Transaction review: Debit / Credit segmented 44, form group with an underlined text field inside a filled row (a sixth row style); 46 dp between the form and "From your phone".
- Update (both): centred title + Done (S8); icon 52 square at x = 16 with text at 80; bullets indented 16.

## Part 3: proposed spacing scale and rhythm rule

All values are existing `AppSpace` / `AppSizes` tokens; nothing new is needed except removing the nudges.

| Relationship | Value | Token |
| --- | --- | --- |
| Page side margin (all compact pages) | 16 | `AppSpace.gutter` |
| Full-screen flows (auth, tour) side margin | 24 | `AppSpace.l` |
| Bar row to large title glyphs (pushed pages) | 12 | `AppSpace.m` |
| Large title to first content | 16 | `AppSpace.gutter` |
| Between sections (card bottom to next section title) | 32 | `AppSpace.xl` |
| Section title to its content | 8 | `AppSpace.s` |
| Group label to its card / group to next group label | 8 / 24 | `AppSpace.s` / `AppSpace.l` |
| Sibling cards in a section | 12 | `AppSpace.m` |
| Standalone rows | 8 | `AppSpace.rowGap` |
| Card and group inner padding | 16 | `AppSpace.gutter` |
| Hero card inner padding | 24 (16 bottom) | `AppSpace.l` |
| Inner radius in a hero | 12 | `AppRadii.sm` |
| Settings row: chip / gap / height | 36 / 12 / 52 (64 two-line) | `AppSizes.tileSm` / `AppSpace.m` |
| Money row: chip / gap / height | 44 / 12 / 64 | `AppSizes.tile` / `AppSpace.m` |
| Form control height | 56 | `AppSizes.button` (fields, pickers, steppers) |
| Sheet: header height / content below header / side | 48 / 16 / 16 | `AppSizes.tapTarget` / `AppSpace.gutter` |
| Sheet pinned action: above / below (plus safe area) | 16 / 16 | `AppSpace.gutter` |
| Scroll end above the dock | 24 | `AppSpace.l` added to dock height and bottom |

Rhythm rule in one line: 32 between sections, 8 from a heading to what it heads, 12 between siblings, 16 inside a card, and nothing in between those numbers.

Type (existing ramp, two changes): page title 34/600; section title 22/500 (was 20); card title and sheet sub-heads 17/500; row title 16/500; secondary 13/400 ink3; group label and eyebrow 13/500 ink2 with 24 above. Figures keep `MoneySize`.

### Order to fix

1. Shared primitives, one change, most screens follow: `SectionHeader` (left 0, top 32, action not inflating the row), `GroupedSection` and a shared field heading replacing `_heading`, `ListRow` gap 12 and switch row height, `RowIcon` 36, `TileIcon` / `CategoryTile` defaults to `AppSizes`, `SectionCard` / `AppTile` / `Slab` padding 16, `HeroCard` without per-screen overrides. Re-render all shots. Fixes S1, S2, S3, S4, S7 on most pages.
2. Page top: `LargeTitleScaffold` capsule on the title row for tab roots, 12 dp back-to-title on pushed pages, 16 title-to-content, remove doubled gutters (Unmatched intro, Bills spacer). Home status line (already in the working tree). Fixes S5.
3. Home specifics: Needs you as money rows, hero bars (track or `maxBar` 32), hero padding 24 both sides, account strip shadow pad, inner radius 12.
4. Sheets: one `SheetHeader` layout (dismiss left, title centred, confirm right), measure non-`SheetAction` widgets, pinned action 16 / 16, chip wrap 8, one control height in forms. Fixes S8 and the sheet notes.
5. Large text: trailing parts stack past 1.3x in Bills and check-capture rows, no mid-word breaks (emails, hosts, category names), Trends columns to the right edge. Fixes S9.
6. Low items: dock clearance, switch-off track on `card2`, colour orphan, Plan tile chip alignment, auth gutter 24, stacked "See all" alignment.

After each group: run `tool/shots/audit_shots_test.dart`, compare light and dark at 1x and 2x, and update `apps/mobile/docs/design-system.md` (spacing table, row kinds, header rule) in the same change.
