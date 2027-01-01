# Design system

One source of truth for how the app looks and moves. It lives in code, so a
change here changes the real screens and the style guide together.

**See it:**

- **Live, in the app:** run a debug build, Settings > About > **Design system**
  (route `/design-system`, debug builds only). Every swatch, type sample,
  spacing bar and component on that screen is read from the same tokens and
  widgets the app uses, with a light/dark switch.
- **As a review page:** [Expense Companion Design System](https://claude.ai/artifact/3uGXtmM3cFKg8jZpr9SAC6)
  (private; only people it is shared with can open it). It shows the tokens per
  theme, the brand book and previews of the main components, and takes
  comments. It **mirrors** the code and is not the source of truth: editing it
  does not change the app.

## Reviewing a change

1. Look at the page or the in-app screen and say what to change (comment on the
   page, or tell Claude in chat).
2. The change is made in the code (`tokens.dart`, `app_theme.dart` or a shared
   widget), so the app picks it up.
3. `flutter test` runs (token rule plus the style guide at 1x and 2x text).
4. The review page is republished from the new values so it matches again.
   When tokens or a component change, update the page in the same piece of
   work; a page that disagrees with the code is a bug.

## How to change something

| I want to... | Edit | What follows |
| --- | --- | --- |
| Change a colour role (text, surface, income, expense, primary) | `lib/theme/tokens.dart` `AppColors.light` / `.dark` | whole app, both themes, style guide |
| Change a category / account-card colour (row icons are neutral) | `RowColors` (deprecated for chips), `AppGradients` in `tokens.dart` | every row, tile, card using it |
| Change spacing, corner radius, shadows, tap target, button height | `AppSpace`, `AppRadii`, `AppShadows`, `AppSizes` in `tokens.dart` | everywhere they are used |
| Change a money format (balance whole rupees, transaction paise) | `lib/core/money_display.dart` (`balanceText`, `cardBalance`, `balanceAmount`) | every balance, never a per-screen flag |
| Change fonts, sizes, tracking, leading | `lib/theme/app_theme.dart` (`textTheme`, `MoneySize`, `moneyFor`) | all text |
| Change a button, field, chip, dialog, sheet, snackbar look | `buildTheme` in `app_theme.dart` | every instance (the app uses the stock widgets, themed) |
| Change a shared component | `lib/shared/*.dart` (below) | every screen using it, plus the style guide |
| Change timing or easing | `Motion` in `lib/shared/motion.dart` | all animations; reduced motion still collapses them |

After a change: open the Design system screen in light and dark, then run
`flutter test` (it checks the rules below and that the style guide renders at
200% text without overflow).

## Rules

1. **No raw colours outside `theme/tokens.dart`.** Use `context.colors`,
   `RowColors`, `AppFixed` or `AppGradients`. `test/design_system_test.dart`
   fails the build on a stray `Color(0x...)`.
2. **No magic spacing.** Use `AppSpace` (4pt grid; side gutter 16). Radii from
   `AppRadii`, sizes from `AppSizes`.
3. **Text comes from the theme.** `Theme.of(context).textTheme.*`, and
   `moneyFor(context, MoneySize.x)` for amounts (tabular figures always). No
   hand-set `fontSize:`, `letterSpacing:` or w700/w800 outside `lib/theme`
   (`test/typography_test.dart`). Tracking only from 20 up (display sizes
   tighten); 17 and below is 0. Weights 400, 500, 600; 600 is the page title
   and the page figures only (plus selected states), never 700. Floor 12 sp. The scale is in `docs/guidelines/design.md` section 4.
4. **Touch targets are at least `AppSizes.tapTarget` (48, Android's minimum)**; a field or picker
   trigger (account and bank pickers, filter pills, entry chips) at least
   `AppSizes.fieldTarget` (48).
4a. **Fields show their outline.** Every field and picker trigger draws
   `fieldBorder` at rest (`#7E7E84` light, `#77777D` dark: at least 3:1 on `bg`,
   `card` and `card2`, WCAG 1.4.11, `test/contrast_test.dart`), `ink` at 2px when
   focused, `expense` on error. The theme's input decoration does this; custom
   fields (the entry panel, the hero amount underline, inline review fields,
   account pills, transfer ends) use the same token. Mirrors `fieldBorder` in
   `packages/ui-tokens`.
5. **Never rely on colour alone.** Direction, warning and status always carry
   an icon or text too (`AmountText` sign, `InlineMessage`, `StatusPill`).
6. **Layouts survive 200% text.** Prefer `Wrap`, `Flexible`, `FittedBox`
   (`scaleDown`) and text-scale-aware heights (`AccountCard.heightOf`) over
   fixed widths. The style guide test runs at 2.0.
7. **Motion goes through `Motion` and honours "remove animations".** Respond
   on touch-down (`Pressable`), keep gestures 1:1 and interruptible, add
   overshoot only after a flick. Haptics only on meaningful moments
   (`Haptics`).
8. **Translucent chrome** (`LiquidGlass`, large-title bar) never stacks a light
   translucent surface on another, and falls back to solid under high contrast
   / reduced transparency.
9. **Contrast is tested, on what reaches the screen.** `test/contrast_test.dart`
   holds the tokens to 4.5:1 on their surfaces in both themes.
   `test/theme_audit_test.dart` checks every `ColorScheme` pair, every
   component theme (snackbar, buttons, dialog, sheet, list, input, chip) and
   real rendered widgets (the Undo snackbar, dialog actions). Change a colour
   token or add a themed widget, then run both.
   - Accent used as text or a text-button label is `link`, never `primary`.
     `primary` is a fill that carries white text; in dark it is too deep to
     read as text on card and card2.
   - The toast has its own tokens (`toast`, `onToast`, `toastAction`). Never
     build a surface from `ink`/`bg`: they swap per theme, which once drew
     white Undo text on a white bar in dark.
   - Do not leave a colour for Material to derive. Every `ColorScheme` role is
     pinned in `buildTheme`; a widget without its own colour then lands on a
     token that is tested.
10a. **Menus:** every ••• / overflow menu is `AppMenuButton` / `showAppMenu` (`lib/shared/menu.dart`), never a stock `PopupMenuButton`. 48dp rows, Lucide 18 icons, destructive last under a hairline in the expense colour, a disabled item says why.
10. **Sheets, dialogs and confirmations:** destructive and irreversible actions
   use `confirmDestructive` (an `AppAlertDialog`: fixed 24 dp padding, Cancel in ink,
   the action in ink or, for a loss, red, both semi-bold); everything else acts at once and
   offers Undo.
11. **Icons and discs grow with the text** (`scaledIconSize`, up to 1.6x); a group on a
    sheet is `card2` in light and dark, with the `line` hairline in dark (`SheetSurfaceScope`, audit H17); list rows take two lines.

## Spacing and rhythm

Rule in one line: **32 between sections, 8 from a heading to what it heads, 12 between siblings, 16 inside a card**,
and nothing in between those numbers. All values are `AppSpace` / `AppSizes` tokens (audit: `docs/research/mobile-spacing-audit.md`).

| Relationship | Value | Token |
| --- | --- | --- |
| Page side margin (compact pages) | 16 | `AppSpace.gutter` |
| Full-screen flows (auth, tour) side margin | 24 | `AppSpace.l` |
| Between sections (card bottom to next section title) | 32 | `AppSpace.xl` (`SectionHeader.top`) |
| Section title to its content | 8 | `AppSpace.s` |
| Group label to its card / group to next label | 8 / 24 | `AppSpace.s` / `AppSpace.l` |
| Sibling cards in a section | 12 | `AppSpace.m` |
| Standalone rows | 8 | `AppSpace.rowGap` |
| Card and group inner padding (`SectionCard`, `AppTile`, `Slab`, messages) | 16 | `AppSpace.gutter` |
| Hero card inner padding (`HeroCard` default, no per-screen override) | 24, bottom 16 | `AppSpace.l` / `AppSpace.gutter` |
| Settings row (`ListRow`): chip / gap / height | 36 / 12 / 52 (64 with a subtitle) | `AppSizes.tileSm` / `AppSpace.m` |
| Money row (`TxnRow`): chip / gap / height | 44 / 12 / 64 | `AppSizes.tile` / `AppSpace.m` |
| Form control height | 56 | `AppSizes.button` |

**Row kinds.** Two, each with one size, both round. Settings, facts and pickers use `ListRow` with a `RowIcon` (36):
text starts at card edge + 64 (`ListRow.textInset`), a switch row is also 52 (the switch shrink-wraps and the whole
row toggles it; the `Switch` keeps the toggled state for TalkBack). Money rows (`TxnRow`, Bills, Budgets, Review,
Weekly recap, Needs you) use a 44 chip (`CategoryTile`, `TileIcon`, `InitialsAvatar` default `AppSizes.tile`) with a 12 gap, text at
card edge + 72, 64 high with two lines (vertical padding 10 around the 44 chip).

**One trailing rule (large text).** A trailing part (amount, value, action) takes at most 40% of the row up to 1.3x
text (`ListRow.trailingShare`, in `ListRow`, Bills and Trends rows through `TrailingShareRow`, which also answers
intrinsic sizes) and stacks under the text past 1.3x, as `TxnRow` does. Amounts in one list keep one size (no scaling
down); an amount wider than its 40% (a Bills amount in the hundreds of crores) drops under the name at its own size. An
action or long status can sit under the text at every size (`ListRow(valueBelow: true)`); a value that is an action (a fix link) takes `valueColor: context.colors.link` (4.5:1 on a card in both themes), any other value is ink3. Nothing splits a word:
one-word values (emails, hosts) ellipsize on one line, and a host in running text wraps only after a dot
(`wrapAtDots`, letters either side of the dot, so `2.5` and `v1.2.3` are left alone).

**Dock clearance.** Under a tab's content: dock height 62 + dock bottom 26 + `AppSpace.l` 24 (`AppSpace.tabBarClearance`, 112), so the last card ends a full group gap above the dock. **Switches.** The off track has the `fieldBorder` outline (3:1 on bg, card and card2) so it shows on a `card2` group; on has none. **Colour swatches** are 4 x 2 at 48 dp. One stepper style (audit L2): a month stepper (Plan, Budgets, Weekly recap) is two `RoundIconButton`s with the label between them; only Plan stops at the current month.

**Sheets.** One `SheetHeader`: 48 high, dismiss (Cancel, Close) left, title centred, confirm (Done, Save, Apply) right, then 16 (`SheetHeader.gap`, `AppSpace.gutter`) before the first content, so a sheet body never pads its own top (the receipt sheet's 48 bar of Close and icon buttons has the same 16). A sheet whose only exit is Done keeps it on the right. The update sheet has no header action by design (audit H15): its one exit is the button under the text (Not now, or Cancel while downloading). A title that wraps to two lines stays centred between the actions up to 1.3x text; past that the actions get their own row above it. An action that is not a way out (Reset filters) is a text button inside the content, not a header slot. The pinned action has 16 above, 16 below plus the safe area (`PinnedActionBar`). Chip rows are 8 apart across; a chip is 36 high in a 48 dp target, so rows add no run spacing. Form controls are 56 (`AppSizes.button`): fields, the kind switch. In the account sheet fields are 12 apart and a `FieldHeading` block opens 24 below the last control.

**Header rule.** `SectionHeader` sits at x = 16 (left 0 inside the page gutter), 32 above, 8 below, and its row is the
title line height whether or not it has a "See all" link: the link is shrink-wrapped and keeps a 48 dp touch area
that takes no layout space. Stacked under the title (past 1.3x text) its label starts at the title's x. A header directly under a page title passes `top: 0` (the page already leaves the title's 16, see Page top); `BucketHeader` (Budgets) follows the same rule: title at the 16 edge, the bucket dot after the name (sized with `scaledIconSize`), 32 between sections. Small group labels
(`GroupedSection`, `DayHeader`) stay at card edge + 16 (x = 32).

**Page top.** A tab root (Home, Transactions, Plan, Accounts) has no bar row of its own: the large title starts under
the status bar and the trailing glass capsule (bell + avatar) sits on the same row, centred on it, at the 16 gutter. The
capsule does not move when the bar collapses; the title wraps in the width left beside the capsule and the title-row
action. On a tab root that action is a round 48 icon button (Accounts' add; tooltip and TalkBack "Add account"), never the
labelled pill, so the title has room; a long word may shrink to 0.85x (`largeTitleFloorBeside`) to stay whole at 320 dp,
and is never split. A pushed page's `TopBarAction` is the labelled pill and its real width is reserved
(`TopBarAction.restWidthOf`, same style and scale cap as the pill). The first content sits 24
(`AppSpace.l`, `tabRootTitleBelow`) under the whole row, capsule included (owner 2026-12-19: 16 read as cramped). A pushed
page keeps the 52 bar row with the round back button and its title's capital letters start 16 (`AppSpace.gutter`,
`pushedTitleGap`; it scales with the title up to 1.3x) under the back button's glass. On every page the title's baseline is
16 from the first content, so a first `SectionHeader` or first labelled `GroupedSection` passes `top: 0` /
`headerTop: 0` (the page already leaves the 16) and no screen adds its own spacer or padding under the title. A page
reached by push from another page (Check capture, Keep capture running) uses this pushed layout. A modal page with an
AppBar and a close X (rationale screens, Bank apps, Extra SMS senders) uses `ModalCloseButton`: the X on the 16 gutter
(`leadingWidth: ModalCloseButton.leadingWidth`) and the body starting `ModalCloseButton.contentTopOf(context)` under the bar, so the
first content is 16 below the glass.
**Transactions top.** One control row: the full-width four-segment kind switch (All / Spent / Received / Moved, each segment at least 48 dp wide, the row 54 dp: a 48 dp segment plus the track's 3 dp either side, growing with text; "All ▾" pill only where four do not fit). In search mode the row cross-fades into the search field at the same height. Under it the info row (`ActivityInfoRow`) holds the month or results line, the filter chips and two 48 dp buttons, Search and Filters (count badge); the first day header sits `AppSpace.s` under it. Nothing below moves between the states.
**Sheet content-high.** The category sheet (`detents: false`) is as tall as its content, a scrolling list over a `PinnedActionBar`; its Kind and "Counts as" controls are 56 dp segmented controls (`SegmentedPills(form: true)`, `BucketPicker` with `SegmentedLook`, each bucket's colour as a dot before its label: Need ink, Want `c.want`, Savings green) and its icon and colour grids spread edge to edge. The room under a pushed page's content is `AppSpace.l` (no dock there). The side margin is the page's own: a child never adds a second gutter inside it.

**Group labels.** `GroupedSection` puts `headerTop` (default 24, `AppSpace.l`, the gap between groups) above its label and
8 below. A caller never adds its own spacer before a labelled group; a first group under a page title passes
`headerTop: 0`. `SkeletonGroupedSection` takes the same parameter. On a sheet the group is `card2`: its neutral `RowIcon`
disc steps off it (`card` in light, `bg` in dark) and its hairlines use `line`, not `line2`. A switch row with a subtitle
has the normal 8 / 8 padding (64 high); only a one-line switch row keeps 4 / 4 (52).

**Inline links.** A link set in running layout (Change split, Confirm all, Forgot password, Skip) uses
`inlineLinkStyle(context, edge:)` from `lib/shared/inline_link.dart`: no padding on the edge that sits on a text column
(`start` or `end`), 8 on the other, a 48 dp touch height. Dialog actions are a fixed 12 padded (`dialogActionPad`) with the
theme's actions padding 12 short of 24 on the end, so the last label ends on the body text's right edge.

**Form segmented control.** `SegmentedPills(form: true)` is 56 (`AppSizes.button`) like the other form controls, with the
raised thumb; page-level filters (Trends months, Review tabs) stay 46. Keypad keys sit 8 apart with no outer margin, so
the outer keys are on the sheet's 16 column.

**Field headings.** One widget, `FieldHeading(label, {caption, inGroup})` in `section_widgets.dart`, for headings over
fields on sheets and forms: `labelMedium` 13/500 ink2, `AppSpace.s` below. `inGroup: false` starts at the field's own edge
(x = 16 on a page); `inGroup: true` is inset 16 like a `GroupedSection` label (x = 32). No per-sheet `_heading`
helpers and no `+4` nudges.

## Money screens: the direction

"Graphite" (ticket 196, on the layout of ticket 194). Calm and neutral, close to the owner's reference screens in
feel but our own: a near-black graphite page in dark and a soft grey page in light, warm off-white figures, quiet
grey cards, off-white pill buttons with dark text in dark and black pills in light, and one warm ember accent used
only for links and small highlights. Apple's craft in how it moves and reads.

- **Navigation (ADR 0037).** Four tabs in a floating glass capsule (Home, Transactions, Plan, Accounts) and beside it
  one round New entry button in the primary colour, the app's main action. The avatar at the right of every tab's top
  bar opens Settings. Review, the Weekly recap and Plan's tools (Budgets, Bills) and Accounts' Credit cards are pages pushed over
  the tabs. The tab list is defined once, in `AppShell.tabs`; the router's branch order matches it. Back on a tab
  other than Home goes to Home; on Home it asks once before exit. Each tab is 1/4 of the capsule (about 48 dp at 320
  wide, where "Transactions" shrinks to fit); labels stop growing at 130% text.
- **One hero card per screen.** `HeroCard` is the bold element, and it follows the theme. Light: a raised white card
  (`heroSurface` #FFFFFF, solid), a 1px hairline (`heroLine`, ink at 9%) and a small
  neutral shadow (`AppShadows.hero`). Dark: one lifted step above `card` (#202023, solid) with a 1px top highlight
  (white at 8%) and no shadow. No glow or grain (ticket #55): the richness is the content. The hero card is one solid surface: the Home and Plan washes were retired (audit K2); `HeroCard(tint:)` and `HeroTint` remain only so screens compile and change nothing, and `heroHome*` / `heroPlan*` Start and End equal `heroSurface`.
  figure (Left to spend today or spent this week on Home, net worth, the Settings card), set large in Bricolage; the day bars are a neutral step
  (`heroBar`, 3:1 on the surface) with the ember accent (`hero`) only on today or the picked day. Its text uses
  `heroInk` and `heroInk2` (7:1 on every stop), handed to its contents as `ink` / `ink2` (`AppColors.onHeroCard`).
  Everything else is quiet: `Card`, `GroupedSection`, `Slab`.
- **Primary is monochrome.** Off-white on dark, black on light: the New entry button, primary buttons, switches when
  on. The warm ember (`link`, `hero`) is the only colour that is not data, and it means only today and the one primary action per screen. The Wants bucket has its own slate-violet data colour, `want` (`#6C63C9` light, 4.92:1 on `card`, 4.08 on `card2`; `#A59CF5` dark, 7.02 and 5.98; owner decision 2026-12-18, audit H1), for the Plan split bar, Trends bar and legend and Budgets; it is not mirrored in `packages/ui-tokens` (the web draws its own bucket colours). Green means money in only (income, Received, a rise in what you keep), never "fine" or "done": a status that is simply fine, such as an on-track budget or a working capture, is ink. Red is money out or a failure; amber is a warning, with its glyph. Section links are ink with a chevron; the review count is an ink badge.
- **Surfaces are quiet.** Cards one tone above the page, a hairline edge in dark, row icons as round neutral tokens (`card2`, `ink2` glyph; `RowIcon.tinted` only where the colour means something).
  `Slab` keeps its lit rim; its corner glow is opt-in (`glow: true`). One level only, never a slab on a hero card.
- **Progress is drawn, not written.** `ProgressRing`, `GlowBar` and the hero's day bars sweep or grow to the value,
  with the number beside them. Words and an icon still carry the state (never colour alone).
- **Pushed screens use `DetailScaffold`** (large title, blurred bar, round back button), never `Scaffold` + `AppBar`.
  Loading uses skeletons shaped like the content (`SkeletonRegion` and its primitives, through `AsyncView`), not a
  spinner; a reload never swaps loaded data back to a skeleton.
- **Motion answers the finger.** Press scales on touch-down (`Slab`, `Pressable`, the New entry button), figures
  count to their value, bars grow in left to right and can be scrubbed with a haptic tick per day, a segment thumb
  glides (one `GlideSegments` for the dock, the side rail and every segment control, draggable), a month or tab change follows the direction of travel. Springs have no overshoot unless a flick caused them.
  Everything collapses under "remove animations".
- **Type:** one scale, 34 / 24 / 20 / 17 / 16 / 15 / 13 / 12. Bricolage Grotesque for the page title (34, 600) and sheet titles (24) and figures from 28 (its optical-size 96 cut, slightly narrow, from 40pt), Inter for everything else (section titles 20 included); `MoneySize` (home 56, hero 48, display 40, large 28, medium 20, row 15, small 13), all tabular, 600 only on home, hero and display (and `large`, Bricolage has no Medium file), 500 below; page figures are never smaller than the 34 title. Sentence case, no all-caps labels, no numbered markers.
- **Copy:** say what the person gets ("₹230 less than this time last week"), not what the system does.

## Home screen widgets

The four widgets (`android/.../widget/`, `docs/widgets.md`) borrow the money screens' look without the app's
runtime: the Home slab's card colour with a hairline in `line2`, the system corner radius, `ink`/`ink2` type with a
bold figure and slight negative tracking, the app's primary as the one accent (the Add `+`), income and expense
colours for amounts and the Quick add arrows, concentric corners, 16dp insets. Colours are `widget_colors.xml`, which
mirrors `tokens.dart` in both themes (`test/widget_colors_test.dart`); any new widget colour must be added there
first. Defaults are small and each widget grows only when stretched.

## Charts

Chosen for Analytics (`lib/features/analytics/`), reusable for any later chart.

- **Drawn with `CustomPaint`, no chart package.** One painter per chart type keeps it on tokens, in step with `Motion` and tiny. Bars: a 4px rounded data end on a flat baseline, a gap between bars (2px for days, 6px for months, 14px for a handful), never thinner than 3px or wider than 48px, a hairline top line with one axis figure.
- **One memorable mark.** The biggest bar is lit in the gold accent (`colors.amber`); the others are quiet ink. Pressing a bar lights that one and dims the rest to 35%. The figure and name of the lit bar are always written above the chart, so colour is never the only signal.
- **Part-to-whole is ranked bars, not a donut:** `GlowBar` rows scaled to the biggest row, each with its share and amount written out and `categoryStyle` colours (the same colour a category has everywhere else).
- **Motion:** bars grow once from the baseline, left to right; press and drag reads 1:1 with a selection tick; it all collapses under "remove animations".
- **Text alternative for every chart:** a spoken summary, TalkBack steps through the bars with swipe up and down, and a "Show values" list under the chart carries every value in text.
- **Hidden balances** blank every figure and axis label; the shape remains.

## Foundations (tokens)

| Group | Where | Notes |
| --- | --- | --- |
| Colour roles | `AppColors` (theme extension, `context.colors`) | Graphite palette: dark is a near-black page, grey cards, warm off-white ink and an off-white `primary`; light is a soft grey page, white cards and a black `primary`; `link` and `hero` are the warm ember accent (today and the one primary action); `want` is the Wants bucket (slate-violet, a data colour). A warning glyph is `amberText` (5.77:1 on `card`), never the raw `RowColors.amber` (2.20:1; `test/shared_widget_fixes_test.dart` scans `lib/shared` for it). |
| Row and category colours | `RowColors` | One solid fill per row icon / category. |
| Fixed colours | `AppFixed` | Ink on saturated fills (`glowViolet` is unused now: the brand mark is flat). Do not change with theme. |
| Gradients | `AppGradients`, `AppColors.brand` | Account cards by type and network (`account`, `network`: dark metals and jewel tones, no blue, white text at 4.5:1 on both ends); The hero card's colours are `AppColors` roles (`heroSurface`, `heroSurface2`, `heroInk`, `heroInk2`, `heroLine`, `heroBar`, and `heroHome*` / `heroPlan*` Start, End, Link for the two washes), per theme; `AppFixed.graphite`, `glowEmber` and `glowSlate` are only for the always-dark sign-in backdrop and the tour's page light, never the hero card. The brand gradient is spent only on onboarding, splash and the brand tile. `AppColors.hero` is the warm gold accent (corner glows, rings on the money screens), `AppFixed.glowGold` the light on the Home hero. |
| Window width | `AppBreakpoints`, `AppLayout`, `WindowClass` (`lib/shared/window_class.dart`) | Compact under 600, medium 600 to 840, expanded 840 and up (by window width, never by device). Column caps 640 and 720 (1040 for a two-column page such as Home, a 400 wide details pane on Activity), form sheet 560, rail 76 wide with 64 tall tabs. See "Wide screens". |
| Spacing | `AppSpace` | xs 4, s 8, m 12, gutter 16, l 24, xl 32, tab-bar clearance. |
| Radius | `AppRadii` | sm 12, md 18, row 22, lg 26, xl 32, pill. |
| Elevation | `AppShadows` | Light: soft shadows. Dark: depth from surface tone. |
| Sizes | `AppSizes` | tap target, button, tile sizes, account card. |
| Type | `buildTheme` text theme, `MoneySize` and `moneyFor` | 34 / 24 / 20 / 17 / 16 / 15 / 13 / 12; Inter (text), Bricolage Grotesque (page and sheet titles, figures from 28; hero cut from 40), tabular figures for money. |
| Motion | `Motion` | fast 140ms, base 260ms, slow 520ms, `settle` (no overshoot), `spring` (momentum only). |

## Wide screens

Layout follows the width of the window (`windowClassOf(context)`), never the kind of device, so a phone on its side,
an iPad in split view and a tablet in portrait all behave by their width. Use `MediaQuery.sizeOf` or a
`LayoutBuilder`, never a platform check, for layout.

- **Compact (under 600):** one column, the floating glass dock. The column is the width minus the gutters.
- **Medium (600 to 840) and expanded (840 and up):** the tabs move to a glass side rail (`AppShell`'s `_SideRail`,
  key `sideRail`): the same four tabs, the Review count on its icon, a tinted pill that slides to the active tab with
  `Motion.settle` (no animation under "remove animations"), tap only (no scrubbing). It floats at the left edge,
  centred vertically, with the soft shadow tier, and scrolls inside itself when the window is shorter than the
  column. Pages sit in the rest of the width in a centred column capped at `AppLayout.contentMedium` (640) or
  `contentExpanded` (720); `LargeTitleScaffold` does this, so every screen built on it follows, and it keeps the notch or rounded corners of a
  phone on its side clear (`MediaQuery.paddingOf`). Room under content is `AppLayout.bottomRoom`, not the tab bar's.
- **Sheets** (`showAppSheet`): the width is capped at `AppLayout.sheetMaxWidth` (560) and centred, so on a wide
  window a form sheet is a form sheet, not a full-width slab; it stands at 88% of the height there (94% on a
  phone) and takes the whole height on a window shorter than `AppBreakpoints.shortHeight` (a phone on its side).
- Check a change at phone (390 wide), phone on its side (844 x 390), iPad (834 x 1194 and 1376 x 1032), an Android
  tablet (800 x 1280) and a third of a screen (320 wide), light and dark, with
  `FLUTTER_ROOT=$(dirname $(dirname $(which flutter))) flutter test tool/shots/adaptive_shots_test.dart --update-goldens`.
- Per-screen two-pane layouts (Home grid, Activity list and detail) come after this foundation.

## Components

Shared building blocks (`lib/shared/`). Use these before writing a new widget.

| Component | File | Use for |
| --- | --- | --- |
| `LargeTitleScaffold` | `large_title_scaffold.dart` | Tab-root page: large title that hands over to a blurred compact bar |
| `AppShell`, `Dock` (floating glass dock), `NewEntryButton` | `app_shell.dart`, `dock/*.dart` | The four tabs (Home: home, Transactions: swap_vert, Plan: pie chart, Accounts: wallet) as icons only, with the Review count on Transactions, on one frosted-glass capsule (62 tall, blur 22, hairline, soft shadow outside only) and beside it the round New entry button (62; under the tabs on the side rail, which keeps labels). The selected tab sits on a lens that glides on a spring; tap, or press and drag along the bar: the lens follows the finger and the tab changes on release. Scrolling down collapses the capsule into a small pill (selected icon and name, 15 sp semibold, count at 12 sp, up to 1.3x text, then ellipsis; the count after the name on Transactions, a dot on the icon otherwise) and the button to 52; scroll up, top or end, 1.2 s of stillness, a tab change or a tap on the pill expands it. Under remove animations it never collapses. |
| `NotificationBell` | `notification_bell.dart` | The bell in the trailing capsule of each tab root; ember dot from `hasUnreadProvider`; opens `/notifications` |
| `ProfileButton`, `ProfileAvatar` | `profile_button.dart` | The quiet graphite initial (36 visible, 48 target, `quiet: true`) inside the trailing `TopBarCapsule` of each tab root (`LargeTitleScaffold(showProfile: true)`), opening Settings; `ProfileAvatar` without `quiet` is the gradient disc, kept only for the Settings card |
| `TopBarCapsule`, `TopBarAction`, `TopBarScope`, `TopBarGlass` | `top_bar.dart` | Direction A "Grouped trailing" (owner pick). Tab root: one glass capsule on the right holding the bell (`NotificationBell`, `notification_bell.dart`: Lucide bell, 48 target, ember `hero` dot while unread, TalkBack "Notifications" / "Notifications, unread") then the avatar (ADR 0038, D3). Pushed page: round back button (glass at rest) and one labelled pill (`TopBarAction`, "+ Add"), so back never looks like an action. When the bar collapses (`TopBarScope.progress`) controls drop their glass (rule 8) and the pill folds to a bare icon; the compact title is centred, one line, capped at 1.3x |
| `GroupedSection`, `ListRow`, `RowIcon` | `widgets/rows.dart` | Settings, pickers and fact lists (grouped list, sentence-case headers, round neutral row tokens) |
| `TxnRow`, `AppTile`, `CategoryTile`, `TileIcon`, `InitialsAvatar` | `widgets/rows.dart`, `widgets/tiles.dart` | Transaction and capture rows, leading tiles |
| `AmountText(money:)`, `moneyFor`, `MoneySize` | `widgets/section_widgets.dart`, `theme/app_theme.dart` | Every money figure. One rule (audit H20): a single transaction (`showSign`, default) carries its sign and direction colour, green in and red out; a total or a category sum (`showSign: false`) is ink with no sign. |
| `GlideSegments` (`shared/glide_pill.dart`) | `glide_pill.dart` | The one gliding pill behind every single-choice tab or segment control (dock, side rail, `SegmentedPills`, `KindSwitch`, `TypeSwitch`, `ActivityKindSwitch`): spring, stretch, drag to scrub, haptic tick, instant under remove animations; the caller draws the labels; the pill look defaults to the one shared thumb (`SegmentedLook.thumbPill`) |
| `SegmentedPills`, `SegmentedLook`, `AccountPill`, `RoundIconButton` | `widgets/pills.dart`, `segmented_look.dart`, `widgets/rows.dart` | One selected look for every single-choice control (audit H13): grey capsule track (`SegmentedLook.track`) and a raised ink thumb (`SegmentedLook.thumb`); a control that builds its own `GlideSegments` takes both from `SegmentedLook`, and a kind colour goes on the amount, not on the thumb. Filters, pickers, back and nav-bar icons (glyph 22, 26 at 200% text; target 48, 52 at 200%; glass fades out in a collapsing bar). On the dark hero card (`HeroSurfaceScope`, set by `HeroCard`) the segmented track sinks to the page tone `bg` with the hero hairline, since `card` is 1.04:1 against the hero surface (`test/contrast_test.dart`) |
| `SectionHeader`, `DayHeader`, `SectionCard` | `widgets/section_widgets.dart`, `widgets/time_labels.dart` | Grouping and headings |
| `InlineMessage`, `StatusPill`, `EmptyState` | `widgets/messages.dart`, `widgets/pills.dart`, `widgets/states.dart` | Feedback: status, warning, empty |
| `ErrorState`, `InlineError`, `ErrorReference`, `errorCopy` | `widgets/states.dart` | A failed load. `ErrorState` (a page region) and `InlineError` (a card, for one part of a page) take the `error` and pick the words by cause: offline "Couldn't load your accounts. Check your connection and try again.", server "Something went wrong on our side. Your data is safe. Try again in a minute." with the reference, not found "This isn't here any more" (an `action` such as Back to cards replaces Retry). The button is always **Retry**. A live region; nothing at all without a session. |
| `errorText`, `errorCauseOf`, `errorReference`, `staleText` | `error_text.dart` | The one way to turn any error into words (`ApiException.plainMessage`, never a raw server string) and its cause (offline, server, not found, other) |
| `AsyncView<T>`, `StaleNotice` | `async_view.dart` | One data region in every state: value first (a reload keeps the data; a failed reload adds `StaleNotice` above it, never a skeleton or an error in its place), nothing for 300 ms, then the skeleton for at least 500 ms, "Still loading. Your connection seems slow." after 5 s, `ErrorState` when nothing loaded. Use it for every `AsyncValue` list or page (Accounts, Budgets, Categories, Credit cards, Card detail, Weekly review, Bills and recurring). |
| `SkeletonRegion`, `SkeletonBox`, `SkeletonText`, `SkeletonListRow`, `SkeletonHero`, `SkeletonPulse`; `Skeleton`, `SkeletonRows` | `skeleton.dart`, `widgets.dart` | Loading shaped like the content. One `SkeletonRegion(label)` per area: one screen-reader node ("Loading accounts"), the bars hidden, a slow opacity pulse (1.5 s, no shimmer) that holds still under "remove animations". `SkeletonText` bars follow the text size, so they grow at 200%. `Skeleton` and `SkeletonRows` are the older one-piece forms (each its own region). |
| `ScreenError`, `installCrashBoundary`, `NotFoundScreen` | `screen_error.dart` | The crash boundary (`ErrorWidget.builder`, set in `main.dart`): "This page didn't load. Something went wrong on our side, not yours. Your data is safe." with Retry (builds the broken part again), Go home and the reference (also the Sentry event's `reference` tag); a one-line note where the broken part is small. `NotFoundScreen` is `GoRouter.errorBuilder`: "This page doesn't exist" with Go home. |
| `RawTextBlock`, `AmountKeypad` | `widgets/messages.dart`, `widgets/keypad.dart` | Original message text, amount entry |
| `NeedsAccount` | `widgets/needs_account.dart` | Why a sheet cannot save yet (no account) with "Add an account" |
| `showAppSheet`, `SheetHeader`, `SheetAction` | `sheets.dart` | Bottom sheets (detents, discard guard) |
| `confirmDestructive`, `AppAlertDialog`, `dialogActionStyle` | `dialogs.dart` | Irreversible confirmations and every dialog (fixed padding, ink Cancel) |
| `scaledIconSize` | `scale.dart` | Glyph, token and disc size that follows the text size (1.6x cap) |
| `SheetSurfaceScope` | `sheet_surface.dart` | Set by `showAppSheet`; groups read it (`groupColor`, `groupShape`) for `card2` in both themes and the `line` hairline in dark |
| `LiquidGlass` | `liquid_glass.dart` | Translucent material |
| `Pressable`, `Entrance`, `BlurSwitcher`, `Pop`, `Spinning` | `motion.dart` | Touch feedback and entrance/transition motion |
| `HeroCard` | `premium.dart` | The one bold surface per screen (Home, Plan, Accounts net worth and the Settings card, all the same solid surface; `HeroTint` changes nothing): follows the theme (raised white card with a hairline and small shadow in light; a lifted step with a top highlight in dark), no glow or grain; its contents read the hero ink through `AppColors.onHeroCard`; `HeroCard.decoration` gives a small drawn piece the same surface |
| `Slab`, `ProgressRing`, `GlowBar`, `DetailScaffold`, `ConfettiBurst`, `HeroFigure`, `AuroraBackdrop` | `premium.dart` | Money screens (Plan, Accounts, Budgets, Goals): raised surface with a lit rim (corner glow opt-in), animated flat ring (no blur, no gradient; audit C1) and flat bar, the pushed-screen header, one-shot confetti, hero figure that counts up, slow colour backdrop. Slab never sits on another slab. |
| `ProgressButton`, `HeroAmountField`, `LiveRing`, `EasedRing`, `ScrollFade` | `sheet_kit.dart` | Form sheets: save button that shows a spinner then a check, the amount typed as a big figure (digits grouped as typed, `AmountGroupingFormatter`; read it with `parseRupeesToPaise`), a ring that follows a slider 1:1 or eases to a tapped value, a scroll body that fades into the pinned button. |
| `Haptics` | `haptics.dart` | Select (tick), success and tab (click), warn and threshold (heavy click). Played by the vibrator through `HapticsChannel.kt`, because Flutter's view-based haptics are silent on many phones; falls back to them if the native call fails. The person's Touch feedback setting wins (audit H4): Android 13+ plays with `VibrationAttributes.USAGE_TOUCH`, below that nothing plays when `HAPTIC_FEEDBACK_ENABLED` is 0 |
| `BrandMark` | `brand_mark.dart` | Logo mark for splash and onboarding |

Feature-level sheets and cards: `ActivityFilterSheet`
(`features/activity/filter_sheet.dart`: date presets, custom range, category
chips), `MonthSheet` (`features/home/month_sheet.dart`: income, spent, net,
categories, accounts; opened from Home's hero when there is no plan).

Feature-level cards that are also in the style guide: `HomeHero`
(`features/home/home_hero.dart`: Left to spend today with the month's figure and spent this week on the hero card, or
spent this week with a "Plan your month" link when there is no plan; wording in `HomeHeroText`), the "Needs you" group
(`features/home/needs_you.dart`: one `GroupedSection` of `ListRow`s, hidden when empty), `AccountCard`
(`features/home/account_card.dart`), `SpendingCard`
(`features/home/spending_card.dart`).

`AccountCard` is drawn as the real-world object for each account type, always
188 x 120: credit card (chip, contactless, network mark, last four), debit and
savings card, banknote (cash), wallet pass, portfolio card (investment). Art
lives in `features/home/account_card_art.dart`; its colours (`CardArt`, network
tints in `AppGradients.network`) are tokens. Last four digits come from
`creditMeta.lastFourDigits` or `smsLastFour` when the server sends them and are
masked by the hide-balance toggle. Icons come from `lucide_icons_flutter`
(`accountIcon` in `labels.dart`); use `LucideIcons` for new icons. `lib/shared/**` has no Material `Icons.*` left (audit H19); the dock uses one Lucide glyph per tab, drawn in the 600 stroke when selected, with the gliding pill.

## Adding a component

1. Build it in `lib/shared/` from tokens only (no raw colours or spacing).
2. Make it safe at 200% text and give it a semantic label if an icon or
   colour carries meaning.
3. Add a demo for it in the matching section of
   `lib/features/design_system/design_system_screen.dart`.
4. Add a row to the table above.
5. `flutter test` must pass (token rule + style guide renders in light, dark,
   1x and 2x text).

## Not covered here

Product behaviour (what a screen does) is in `docs/architecture.md`. The
security and Play documentation is in `docs/security.md` and `docs/play/`.

## Words, dates and icons (HIG audit wave 3)

| Meaning | Word | Never |
| --- | --- | --- |
| Money out | Spent (rows "Spent · HDFC"), button "Add spending" | Debit, Paid, Expense |
| Money in | Received, button "Add money in" | Credit, Income, Came in |
| Between accounts | Moved, button "Move money" | Transfer (as a kind) |
| Who a payment went to | "Paid to" (money in: "From"); the Trends list is "Top places you paid" | Merchant, Payee |
| Repeating payments | Bills (sheets "New bill" / "Edit bill") | Recurring |
| Writes waiting to send | entries ("Send 2 entries that are waiting to this account?") | saves |

Category kind headers in Settings > Categories stay "Spending" / "Income" (they name a kind of category, not a flow of money).

**One date format:** `shortDay` in `lib/core/dates.dart`: "19 Nov", the year only when it is not this year ("19 Nov 2025"); ranges `dayRangeText` "1 Nov \u2013 8 Nov". `dayLabel` and `relativeTime` in `shared/widgets/time_labels.dart` use it and add Today / Yesterday and "5 min ago". Never write `DateFormat('d MMM')` or `d/M/y` by hand. Month names ("November") are not days and stay as they are.

**Lucide only:** no Material `Icons.*` anywhere in `lib/` (`test/lucide_only_test.dart` fails the build). Category icon keys (`utensils`, `basket`, ...) are unchanged and map to the same Lucide glyphs as the web (`categoryIconOf` in `lib/core/category_style.dart`).
