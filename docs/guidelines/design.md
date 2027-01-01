# Design guidelines

How Trace looks, reads and moves, on web and mobile. Every UI change follows this file. Decision record: [ADR 0017](../adr/0017-design-tokens-and-ui-stack.md).

- **Mobile** reproduces the original app's screens, layouts and flows (`../expense-tracker-mobile`) unless the owner asks for a change. Read the matching Flutter feature first and note any difference.
- **Web** is designed fresh in the same visual language, and is fully fluid.

## 1. Principles

1. **Calm and neutral.** Graphite surfaces and one warm accent, so money reads clearly without alarm colours everywhere.
2. **One bold thing per screen.** A single hero card or figure carries the screen; everything else is quiet.
3. **Say what the person gets,** not what the system does ("₹230 less than this time last week").
4. **Fast first.** Design within the performance budgets ([performance.md](../performance.md)). Decoration must not cost first-load JavaScript.
5. **Accessible by default:** contrast, focus, large text, reduced motion and screen readers aren't optional extras.

## 2. Where it lives

| What | Where |
|---|---|
| Tokens: colour, type, spacing, radii, motion (the only source) | `packages/ui-tokens/src/index.ts` |
| Web CSS variables (generated, never edited) | `packages/ui-tokens/src/tokens.css`: `pnpm --filter @trace/ui-tokens gen` |
| Web theme (Tailwind and shadcn mapping, type classes, `page` container) | `apps/web/src/index.css` |
| Web primitives | `apps/web/src/components/ui/` (shadcn, restyled) |
| Mobile tokens and components | `apps/mobile/lib/theme/tokens.dart`, `apps/mobile/lib/shared/`; rules in `apps/mobile/docs/design-system.md` |
| Brand pieces (both apps) | `components/brand/` (BrandMark, HeroCard, CategoryTile) |

## 3. Colour

**Palette, "Graphite":**
- Dark mode: a near-black page `bg` (#101011), cards one tone up (`card`, `card2`), and warm off-white text (`ink`).
- Light mode: a soft grey page (#F4F4F2), white cards, near-black text.

| Role | Use for | Never |
|---|---|---|
| `bg`, `card`, `card2` | Page, raised surface, inputs and pressed rows | Stacking a card on a card of the same tone |
| `ink`, `ink2`, `ink3` | Primary, secondary and tertiary text | `ink3` for anything you must read to act |
| `primary` / `onPrimary` | The main button fill: black in light, off-white in dark | As a text colour |
| `link` | The ember accent **as text**, only for the screen's one primary action (mobile: navigation links are `ink`, see Colour rules) | As a button fill, or on every link |
| `hero` | The ember **as a fill**: today's day bar, rings, small fills, and (Home redesign) buttons and tiles. Fills are allowed now: `emberStart` to `emberEnd` is the gradient on the Left today tile, the credit card face and the ember button, with `onHero` ink on it (4.5:1 checked at both stops) | As body text |
| `heroSurface`, `heroSurface2`, `heroInk`, `heroInk2`, `heroLine`, `heroBar` | The hero card, per theme (see below) | Coloured glows or grain on it |
| `heroHomeStart/End/Link`, `heroPlanStart/End/Link` | Web: the tinted Home (ember) and Plan (sea-green) hero washes. Mobile: retired, equal to the solid hero surface (audit K2) | Any new use on mobile |
| `income` / `expense` | Money direction, always with a sign or icon too | As the only signal |
| `toast` / `onToast` | Toasts and snackbars | Deriving toasts from `ink` or `bg` |
| `rowColors` | Web: a fill per category or row icon. Mobile: deprecated for chips (`RowIcon` and `TileIcon` are neutral); only meaningful colour | Chrome icons, large areas |

Rules:
- **No raw colours** outside `packages/ui-tokens`. Web uses the token classes (`bg-card`, `text-ink2`, `text-link`) or `var(--t-*)`; mobile uses `useTheme().c` and the token constants.
- **4.5:1 contrast** for text in both themes. It's tested in `packages/ui-tokens/src/css.test.ts`; add the pair there when you add a text colour.
- **Never colour alone:** errors, states and direction always carry an icon or words too.

**Colour rules (mobile first; the web follows, audit K1 to K3 and P4):** colour only where it means something.
- **One meaning per colour.** Red: money out and permanent deletes. Ember (`link`, `hero`): "today, now" and the one primary action per screen. Amber: a warning that needs action. Green: money in.
- **Icon chips are neutral:** `card2` fill, `ink2` glyph (`RowIcon`, `TileIcon`, `InitialsAvatar`, `ProfileAvatar`), in both themes. A chip is tinted only when its colour carries meaning (`RowIcon.tinted` or `meaningful: true`): income or expense marks, a category colour the person chose, warning or error status. Never a hue picked to tell rows apart.
- **Surfaces are solid:** the hero card, the avatar and the brand mark are flat, with no wash, gradient or glow. A `Slab` corner glow and the budget glow are off (`Slab(glow: true)` is opt-in); bars are flat fills.
- **Links are ink at 500** with a trailing Lucide chevron-right scaled with the text ("See all >"), not the ember. Text buttons default to ink. The ember is kept for the one primary action (Review's "Confirm all").
- **Badges are ink** with `onPrimary` text (the dock's Review count), never expense red.

## 4. Typography

- **Fonts:** Bricolage Grotesque for the page title (the one `h1`) and for big figures from 1.75rem; Inter for everything else, including `h2` and `h3`. Money uses **tabular figures**.
- **Web scale** (rem, so it follows the user's font size; names stay, values changed 2026-12-15, see `docs/research/typography-audit-web.md`):

| Role | Class | rem | Weight | Line height |
|---|---|---|---|---|
| Hero figure | `text-figure-lg` | clamp 3 to 4.5 | 600 | 1 |
| Page figure | `text-figure` | clamp 2.25 to 2.75 | 600 | 1.05 |
| Auth page title only | `text-large-title` | 2.125 | 600 | 1.08 |
| Page title (`h1`, Bricolage) | `text-title1` | 1.75 | 600 | 1.15 |
| Dialog and sheet title | `text-title2` | 1.375 | 600 | 1.2 |
| Section or card title (`h2`, Inter) | `text-title3` | 1.25 | 600 | 1.25 |
| Sub-section (`h3`), small figure | `text-headline` | 1.0625 | 600 | 1.25 |
| Row title | `text-subhead` | 0.9375 | 500 | 1.3 |
| Row amount | `text-subhead font-semibold` | 0.9375 | 600 | 1.3 |
| App body | `text-body-sm` | 0.9375 | 400 | 1.45 |
| Inputs, intros | `text-body` | 1.0625 | 400 | 1.5 |
| Meta, labels, group headers | `text-footnote` | 0.8125 | 400 (headers 600) | 1.4 |
| Floor (badges, chart ticks) | `text-caption2` | 0.75 | 500 | 1.3 |

- **Deprecated aliases**, do not use in new code: `text-label` (= `text-headline`), `text-caption` (= `text-footnote`), `text-callout` (= `text-body`).
- **Fluid web display sizes** (`clamp()`, no breakpoints): `text-display` (hero headline), `text-section` (section headings), `text-lead` (intro paragraphs), `text-figure` (page figures), `text-figure-lg` (the hero figure).
- **Mobile:** the Flutter scale below. Text comes from `Theme.of(context).textTheme.*` and amounts from `moneyFor(context, MoneySize.x)`.
- Never use a pixel font size (`text-[17px]`) or Tailwind's `text-sm`, `text-xs`, `text-base`; use a scale class.
- **Rules (web):**
  - One `h1` per page, in Bricolage. `h2` and `h3` are Inter.
  - Weights 400, 500 and 600 only (no 700).
  - A row title is 500 and its amount is 600.
  - A key figure is never smaller than the page title.
  - Nothing under 0.75rem.
  - No tracking below 1.25rem; only display sizes tighten (title1 and up).
  - `ink3` is lighter than `ink2` but still 4.5:1 on `card` and `card2`; the light `amber` is dark enough for text on `card2`. `css.test.ts` guards both.

- **Mobile scale (Flutter, `apps/mobile`, sp).** Set in `lib/theme/app_theme.dart`; `test/typography_test.dart` pins it. Eight sizes: 34 / 24 / 20 / 17 / 16 / 15 / 13 / 12. Bricolage only from 24 up. Tracking is 0 at 17 and below.

| Role | Font | Size / height | Weight | Tracking | Colour | Used for |
|---|---|---|---|---|---|---|
| `displaySmall` | Bricolage | 34 / 1.1 | 600 | -0.4 | ink | Page title (one per screen), auth and onboarding titles. Home's is "Home", like the dock |
| `headlineSmall` | Bricolage | 24 / 1.2 | 600 (Bricolage has no Medium file) | -0.3 | ink | Sheet and dialog title (2 lines), Settings name, Lock |
| `titleLarge` | Inter | 20 / 1.25 | 500 | -0.2 | ink | Section title (`SectionHeader`), error and empty title |
| `titleMedium` | Inter | 17 / 1.3 | 500 | 0 | ink | Card title, pinned bar title, sub-section |
| `titleSmall` | Inter | 15 / 1.3 | 500 | 0 | ink | Row title |
| `bodyLarge` | Inter | 16 / 1.45 | 400 | 0 | ink | Inputs, intro paragraphs, sheet body |
| `bodyMedium` | Inter | 15 / 1.45 | 400 | 0 | ink2 | Body, secondary line |
| `labelLarge` | Inter | 16 / 1.25 | 500 | 0 | ink | Buttons, toast, action links |
| `labelMedium` | Inter | 13 / 1.3 | 500 | 0 | ink2 | Chips, segmented pills, field labels, group label (`GroupedSection` header, `DayHeader`) |
| `bodySmall` | Inter | 13 / 1.4 | 400 | 0 | ink3 | Row subtitle, meta, footers, raw message text (JetBrains Mono Regular) |
| `labelSmall` | Inter | 12 / 1.3 | 500 | 0 | ink3 | The floor: badges, chart ticks, dock labels |

  `displayLarge`, `displayMedium`, `headlineLarge` and `headlineMedium` are copies of `displaySmall`, so a stray use never shows a Material default.

| `MoneySize` | sp | Font | Weight | Tracking | Where |
|---|---|---|---|---|---|
| `home` | 56 | Bricolage Display | 600 | -0.5 | Home hero only |
| `hero` | 48 | Bricolage Display | 600 | -0.4 | Plan hero, net worth, amount field in sheets |
| `display` | 40 | Bricolage Display | 600 | -0.2 | Page figures (Plan, Budgets, card detail, recap, receipt) |
| `large` | 28 | Bricolage | 600 (no Medium file) | -0.2 | Figures in cards and sheets |
| `medium` | 20 | Inter | 500 | 0 | Card balance, month sheet, keypad |
| `row` | 16 | Inter | 500 | 0 | Every row amount (same size and weight as a row title, 16/500) |
| `small` | 13 | Inter | 500 | 0 | Day totals, field hints |

- **Rules (mobile):**
  1. One page title per screen (`LargeTitleScaffold` or `DetailScaffold`). No other text reaches 34 except money.
  2. A figure is never smaller than the heading above it: page figures are 40 or more, figures in cards 20 or more, and a row amount equals its row title in size and weight (it is told apart by its position, tabular figures and colour).
  3. Weight is hierarchy, so it is rationed. 500 is the working weight (headings, links, buttons, row titles, amounts). 600 only on the page title and the page figures (`MoneySize` home, hero, display); the exceptions are `headlineSmall` and `MoneySize.large` (Bricolage ships no Medium file), a selected segment or pill, an unread title and a dialog's confirming action. No 700 or 800 (Bricolage Bold is no longer bundled).
  3a. Two heading roles, no third. The **section title** is `titleLarge` (20/500 ink) via `SectionHeader`, for a block of content on a dashboard screen (Home, Plan, Weekly recap, Trends): 24 above, 8 below. The **group label** is `labelMedium` (13/500 ink2, sentence case), 24 above and 8 below, only directly above an inset grouped list (`GroupedSection` header: Accounts, Settings, sheets) and as the day header in Transactions and Review (`DayHeader`, the day total right-aligned in the same style). A card's own title is `titleMedium`; a row title `titleSmall`. Nothing else is set as a heading, and a skeleton measures the same style.
  3b. The page title is capped at 1.3x text scale (`LargeTitleScaffold`), so content grows more than the title.
  4. Floor 12 sp. The one exception is a drawn wordmark hidden from TalkBack (the card network name on an account card, about 9 sp).
  5. Survive 200% text: headings wrap, and a sheet title (`SheetHeader`) that no longer fits on one line between its actions moves to its own full-width row under them, left-aligned, never split mid-word; a day header (`DayHeader`) stacks its action under the date, rows wrap or stack, hero figures scale down in a `FittedBox`. Only decorative pictures hidden from TalkBack (avatar initials, drawn card wordmarks) may ignore the text size.
  6. **Mobile icons, tokens and discs grow with the text** (audit P1): a meaningful glyph, row token, chevron, status icon, ring or numbered disc is sized with `scaledIconSize(context, base, max: 1.6)` (`lib/shared/scale.dart`, built on `MediaQuery.textScalerOf`), so it is exactly `base` at 100% and at most 1.6x. A ring or disc that holds text grows with it (`LiveRing` fits its figure in a `FittedBox`); never let a number spill out of its circle.
  7. **Mobile list rows show their words** (audit P2): `ListRow` titles and subtitles take two lines at every size (unlimited from 1.3x text); never cut a subtitle to one line. An action a row needs shown (Check capture's fix) is the row's `value`, not a second subtitle line.
  8. **A group on a sheet has an edge** (audit P3): in light the sheet is white like a card, so a `GroupedSection` or receipt group inside `showAppSheet` is `card2` (set once by `SheetSurfaceScope`); dark is unchanged.
  9. **Mobile touch targets are 48 dp** (audit P8, `AppSizes.tapTarget`, Android's minimum).
  10. **Mobile dialogs** (audit P10): built with `AppAlertDialog` (24 dp padding that does not shrink at 200% text) and `showAppDialog`. Cancel and "Not now" are ink; the action the dialog asks for is ink and semi-bold; an action that loses something is the expense red and semi-bold (`dialogActionStyle`). The ember is not used in dialogs.
  11. **Reversible actions never ask first** (audit P5): delete a transaction acts at once with an Undo snackbar. A permanent loss (Delete account) asks, with a red primary button (`ProgressButton(destructive: true)`), and its explanation is in ink with only the loss ("cannot be undone") emphasised.
  6. Tabular figures for every money figure and changing count.
  7. `ink`, `ink2`, `ink3` are visibly different (at least 1.6:1 between ink2 and ink3, 1.7:1 between ink and ink2; ink3 is held at the 4.5:1 floor on `card2`, so ink2 moves away from it) and each passes 4.5:1 on `bg`, `card`, `card2` and the hero stops (`test/contrast_test.dart`).
  8. Sentence case. No uppercase labels, no italic emphasis, no tracked small text.
  9. No hand-set `fontSize:`, `letterSpacing:` or w700/w800 outside `lib/theme` (`test/typography_test.dart`).
- Sentence case everywhere; no all-caps labels. Keep line length readable: paragraphs at most about 60ch (`max-w-[60ch]`).

## 5. Space, shape and elevation

- **Spacing:** 4pt grid (`space` tokens: 4, 8, 12, 16 gutter, 24, 32). On web use Tailwind's rem spacing; fluid section spacing uses `clamp()`.
- **Radii:** `sm` 12, `md` 18, `row` 22, `lg` 26, `xl` 32, `pill`. Chips are pills; mobile buttons are stadiums like the web's; cards use `lg`/`xl`; inputs use `md`.
- **Continuous corners (squircles), Apple-style:** (Home redesign: panels use `radius-panel` 28, wells 16, controls 14, chips 8; all squircle through the one global rule, never per component.)
  - **Web:** every rounded corner gets `corner-shape: squircle` where the browser supports it (Chrome/Edge 139+; a global rule in `index.css`). Elsewhere it stays an ordinary round corner, and the radii already run high to suit both.
  - **Exempt:** circles and pills (`rounded-full`: avatars, dots, pill buttons) keep their exact shape, as on iOS.
  - **Mobile (Flutter):** most surfaces (cards, sheets, dialogs, fields, chips) are plain `RoundedRectangleBorder` or `OutlineInputBorder` with the `AppRadii` values, and buttons, pills and segmented controls are stadiums. Only the auth screens use real continuous corners: `squircle(radius)` in `lib/features/auth/auth_widgets.dart` is a `ContinuousRectangleBorder` (radius doubled, as Flutter draws it) for the auth fields, the sheet-look card and the visual's card. Circles and stadiums stay exact.
- **Elevation:** cards are flat in both themes: `bg-card` and a 1px hairline (`ring-1 ring-line2`), no shadow (light mode's white-on-grey and dark mode's tone step already separate them). Only what floats or leads keeps a shadow: `HeroSurface`, the detail sheet and dialogs, the floating sidebar (`panelShadow`).
- **Cards (web):** one component, `Card` (`components/layout/card.tsx`): `rounded-lg bg-card ring-1 ring-line2`, never another radius (`rounded-xl` and `rounded-md` cards are bugs) and never an inline copy of its class string. Padding is chosen with `padding`: `content` (default, `p-5`, a stack with `gap-3`) for a card of text, figures and controls; `list` (`p-2`) for a card of rows, where each row brings its own `px-3`; `none` when a table or a divided list runs edge to edge. No `p-3`, `p-4` or `px-5 pb-2` outliers. Its top line is `CardHeader`.
- **Page stacks** (the gap between a page's cards) are `gap-4.5` everywhere, signed in or admin; never `gap-3`, `gap-4` or `gap-5` between cards.
- **Text links:** the accent as text is `TextLink` (`components/ui/text-link.tsx`): `text-link`, `hover:underline` and the `focus-visible:ring-3 focus-visible:ring-ring/40` ring, icons `size-4`. `tone="home"` or `"plan"` swaps in `text-hero-home-link` / `text-hero-plan-link` on those hero washes only. A router link with `to`, a button with `onClick`. No hand-written `text-link` links. Link wording is sentence case and consistent: "See all" for a list (the card's list opens in full), "Open plan" and the like only where the target is a page and not a list.
- **Segmented choices:** `Segmented` (`components/ui/segmented.tsx`) for a choice of one that stays on the page (range, type, week start), `Tabs` for what a page shows (both are `rounded-full bg-card2 p-1` with the picked option a `primary` pill). `sm` is `h-9 text-footnote` (inside a toolbar or a card), `md` is `h-11 text-subhead` (page header, forms). Options may wrap onto two lines and shrink (`min-w-0`, `leading-tight`, `px-3` on a phone) so a segment never overflows its card; `Tabs` do the same. A choice that saves at once passes `instant` (arrows only move focus).
- **Switches:** an on/off setting is `SwitchRow` on `Switch`. No checkbox styled as a switch, and no `accent-[var(--t-link)]`: `link` is never a fill (§3); native checkboxes and ranges use `accent-primary`.
- **Optional fields:** what most people can leave alone sits behind `Disclosure` (`components/ui/disclosure.tsx`: a 44px button with `aria-expanded`, the content kept mounted). The closed line says what applies ("Bank: HDFC, from the name"); it opens for an error inside it (`forceOpen`) and starts open when editing.
- **Meters:** a "value of max" bar is `Meter` (`role="meter"`, tone `ok`, `near`, `over` or `hero`, an optional pace marker). Never `bg-link`.
- **Buttons:** a page-level action (header actions, the one button of a card or a banner) is the default size, 44 tall. `size="sm"` is only for a button inside a dense row (Restore on a category row, Retry in a strip).
- **The hero card follows the theme** (ticket #55). Light: a raised white card, `heroSurface` #FFFFFF to `heroSurface2` #FBFBF9 top to bottom, a 1px `heroLine` hairline (ink at 9%) and a soft small neutral shadow. Dark: one lifted step above `card`, #202023 to #18181A, a 1px top highlight (`heroLine`, white at 8%) and no shadow. Its text is `heroInk` / `heroInk2` (7:1 on both stops, Apple's aim for small custom text in dark mode). **Home and Plan tint it** (`HeroSurface tone="home" | "plan"`): a 160deg wash from `heroHomeStart` to `heroHomeEnd` (light #FFFFFF 40% to #FDE6D6; dark #1C1C20 35% to #3A2418, link #A64F1A / #F0A06B) or `heroPlanStart` to `heroPlanEnd` (light #FFFFFF to #D8EFEC; dark #1C1C20 to #12322F, link #0F6B63 / #6FD1C4). Accent text on a wash uses `heroHomeLink` / `heroPlanLink` (4.5:1 on both stops), `heroInk2` holds 7:1 on both; the tests enforce it. The landing band stays neutral; the Accounts net worth card is a plain `card` surface (direction B). No glow or grain: the richness is the content, the figure set large in Bricolage and the day bars in `heroBar` (3:1) with the `hero` accent only on today or the picked day. Controls on it use the theme's own roles (`card2` track, `primary` for the selected segment).
- **Colour lives in content, with one exception: the app shell (direction B).** Rendered objects (account card faces) carry gradients; charts carry their data hues. The signed-in page backdrop is the base `bg` with one warm radial glow near the top (`pageGlow`, drawn by the `app-backdrop` utility; a pale peach in light, a dark ember brown in dark) and the sidebar is a translucent panel with a soft shadow (`panelShadow`). Everything else stays flat: buttons, avatars and the logo carry no washes, glows or gradient fills (unslop audit, issue #31).
- **Landing exception: the framed hero.** The public landing (only) draws a large rounded frame on the token washes (`hero-home-end` and `hero-plan-end`) with a dark `brand-1` band at its foot, and Trace's own screens floating over it (`features/landing/components/mock-*.tsx`, `hero-scene.tsx`). The mocks are sized in `em`, so one `font-size` on their holder scales a whole scene (`calc(100cqw / 52)` in the hero); they are `aria-hidden` with an `sr-only` text equivalent, say "sample data" once, and load in once with `card-in` (reduced motion collapses it). The mocks and orbit lines live in `components/marketing/` (shared); the auth pages reuse them in a smaller panel. Reuse the mocks for any marketing page; don't use the wash in the signed-in app.
- **Sizes:**
  - Minimum touch target 44; main buttons 56 tall (mobile) or `size="lg"` (web).
  - Icons: 18–20 inline, 24 in tiles.

## 6. Layout and responsiveness

**Web: fully fluid, no fixed pixel widths.**
- Public pages (landing) use the `page` container: side margins grow with the window (`clamp(1rem, 6vw, 8rem)`) and content fills the rest, capped only at 120rem.
- Signed-in pages use `app-page` (in `AppShell`): the sidebar already frames them, so the content starts right after the sidebar and runs to the right edge with a fluid gutter (`clamp(1rem, 2vw, 1.5rem)`, no centring, so a collapsed rail hands its space to the content); only past 110rem is it capped, and then it stays at the start. Pages fill the width: wide lists use ledger `cells` instead of a narrow cap, and don't cap cards to leave empty space on the right. Don't put `page` inside the app.
- Inside pages, use grids with `fr`, %, `ch` and `clamp()`. Rem widths are fine for forms (`max-w-md`) and readable text measures.
- Breakpoints are Tailwind's (`sm` 40rem, `md` 48rem, `lg` 64rem), used to change layout (one column to two), not to resize everything.
- Check at 360, 768, 1024, 1440 and 1920–2560 px: no horizontal scroll, nothing clipped.
- A grid that only sets columns at a breakpoint (`lg:grid-cols-…`) must also say `grid-cols-1`: without it the single column is as wide as its widest content and the page scrolls sideways on a phone.
- **Scroll model (signed-in pages):** the page (the document) scrolls; nothing else does except dialogs, the detail sheet and long admin tables (`AdminTableScroll`: capped at `min(70dvh, 44rem)`, sticky header, a focusable named region). **Opening an item never changes the page's layout** (a grid that switched to two columns moved the list by 0.38 CLS): the opened item is always `DetailDialog`, a modal sheet over the page. From 64rem it is a right-hand sheet (inset 0.6rem like the sidebar, `clamp(24rem,32vw,34rem)` wide, full height, slides in from the right); from 40rem a centred dialog; on phones a bottom sheet. Its header (title, close, "Your edits will be lost") stays pinned while its content scrolls with `overscroll-contain`, and opening another item starts it at the top (`itemKey`). A navigation that only changes a search param on the same page (`?open=`) passes `resetScroll: false`, or the router jumps the page to the top. Infinite lists observe the viewport (`IntersectionObserver` with no `root`), which is right because the page is the scroller.
- Bottom sheets (a dialog below 40rem) pad the bottom of their scrolling content by `max(<normal padding>, env(safe-area-inset-bottom))` so the last row and buttons clear the iPhone home indicator; `max-h-[92dvh]` already keeps the top clear of the notch.
- A CSS variable works in `style` or a class, never in an SVG attribute: write `style={{ stroke: "var(--t-…)" }}`, not `stroke="var(--t-…)"` (the budget ring drew nothing because of it).

**Mobile.**
- One column with a gutter of 16 (24 on full-screen pages such as the tour and auth); content is capped at `layout.contentMedium` on wide screens.
- Respect safe areas (`SafeAreaView`), the keyboard (`KeyboardAvoidingView` plus a scrolling form), and 200% text: let it scroll, never clip.

## 7. Navigation

Web shell (Home redesign): the floating sidebar is the approved mockup and nothing more: the brand row, then groups Menu (Home, Transactions with the review count, Plan, Bills, Accounts, Cards (the credit cards page), Trends) and Account (Settings). Below: "Upcoming bills" (up to 3, the first tinted ember; hidden when none; "See all" opens Bills), the "N payments to check" card (links to Review); the sidebar ends there (no theme switch, no account avatar: theme and the account menu live in every page header). No New entry or Search row, no More group, no Admin group: Review, Weekly recap, Notifications (the bell), Budgets and the admin pages stay reachable through their doors and ⌘K. Surface `sidebarSurface`; the active row sits on `well` with a link-coloured icon. New tokens (light and dark, contrast tested in `css.test.ts`): `sidebarSurface`, `well`, `emberStart`, `emberEnd`, `reviewGlow`, `faceDark*`, `faceLight*`, `onFaceDark`, `onFaceLight`, `chartSpent`, `chartKept`, `chartOther`, and `cardFaces.chip`.

Account menu (web): compact, 16rem wide. A 2rem avatar with the name (subhead, semibold) and email (caption, `ink3`), then Settings and Admin (admins only) as 2.25rem rows (2.75rem under `pointer:coarse`), then ONE Theme row (label left, an icon-only System / Light / Dark `Segmented` right; changing it keeps the menu open), then a separator and an expense-tinted Sign out.

Home's header morphs on scroll. `DashboardHeader` is one element, never two: it is `position: sticky` with a negative `top` (`calc(bar-top - range)`, the range being the height of its top part, measured with a `ResizeObserver`), so as the page scrolls it slides up until only its bottom row (the compact bar, 3.5rem) stays pinned. Its own height never changes, so nothing below it moves. `useMorphProgress` writes `--p` (0 at rest, 1 pinned, from `morphProgress`) on the header with one passive scroll listener throttled to a frame (no re-render per frame, no `animation-timeline`, so every browser behaves the same), and CSS interpolates from it: the greeting (the h1) scales from `text-title1` down to `text-headline` by transform (origin left, no reflow; a smaller scale on phones), the summary fades and lifts, the date chip fades, the search button keeps one button and its label fades to the icon, the name beside the avatar folds away, the chips lose their card fill and ring, the side inset grows to 0.75rem and a frosted layer (`bg-card/80`, blur, `line2` ring, soft shadow) fades in with the radius growing to `rounded-panel`. One set of controls (no duplicates; from 48rem a New entry button joins them only while the first steps replace the panels); there are no transitions, so reduced motion needs nothing extra. The header lets pointer events through except on its controls; menus and popovers (z-50) open above it (z-30). A page with a different header does not copy this: only Home morphs.


Decided in [ADR 0037](../adr/0037-navigation-four-tabs.md), the same on web and Android: **four tabs** (Home, Transactions, Plan, Accounts) and a **New entry** button. One home per concept: Transactions owns every payment and the Review inbox (banner plus `/review`); Plan owns the month (Left to spend in full with how it was worked out, budgets, the month's bills, where the pay goes, Weekly recap and Trends); Accounts owns what you have and owe. Other screens link to a concept's home, never copy it. Settings opens from the account pill at the foot of the sidebar (or its sheet on phones); on web the sidebar also carries Bills, Trends and Cards (the credit cards page); admin pages open from the account menu. Names are plain and shared: Home (was Overview), Settings (was Profile), Weekly recap (was Weekly review), Bills (was Bills and recurring), Accounts (was Wallet).

**Android:**

| Window | Navigation |
|---|---|
| Under 600 | A floating glass dock (frosted capsule 62 tall, 16 from the sides, 26 above the safe area, maximum 420 wide) with the four tabs as icons only (home, swap, pie chart, wallet; filled when selected) and the round 62 New entry button beside it. A soft lens springs to the active tab and stretches while it travels. Press and drag along the bar to scrub: a tick per tab, and the tab changes on release. Scrolling down collapses the capsule to a small pill (the selected icon and its name) and the button to 52; scroll up, the top or end of the page, 1.2 s of stillness, a tab change or a tap on the pill expands it; with remove animations it never collapses. Names show only in the pill, the tooltip and the screen reader label |
| 600 and up | A glass side rail at the left edge, vertically centred, with the four tabs and the New entry button under it |
| Every tab root | `LargeTitleScreen`: a large title that hands over to a blurred compact bar within 44 of scroll; the profile avatar on the right opens Settings |
| Pushed pages | Review, Weekly recap, Bills, Settings: the same screen with `back`; New entry opens as a sheet |
| Android back | On a tab, back goes to Home; on Home, "Press back again to exit" |

**Web: the app shell (direction B).**

| Window | Navigation |
|---|---|
| 64rem and up | A **floating sidebar** inset 0.6rem from the window edges: radius 1rem, a translucent `sidebar` fill (80%) with backdrop blur, a 1px `sidebar-border` edge and a soft `panelShadow`. Top: the Trace mark and name with the Collapse button. Then groups set close to their items (label above the group, `ink3`, sentence case; Home redesign): **Menu** (Home, Transactions with its review count, Plan, Bills, Accounts, Cards, Trends) and **Account** (Settings), then Upcoming bills, and the payments-to-check card. Rows are 2.25rem tall with a 0.125rem gap and a fixed 2.25rem icon column (1.125rem icon, one-line label), so the whole list fits a 792px-tall window without scrolling. Admin is not in the sidebar: for an admin only (the session's role is admin; `/api/admin/me` is asked for the permissions, so other people make no request and see no 403) the account menu has an Admin entry, and ⌘K lists the admin pages. The Collapse button (⌘B) is a small round ghost icon button at the end of the brand row (`aria-expanded`). Foot: the review card only; theme and the account menu (Settings, Admin for admins, theme, sign out) are in the page header's account button |
| Rows | 2.75rem tall, fully rounded pills with a 2.75rem icon slot (icons 1.375rem). The current page is a filled pill (`card2`), semibold, with an ember icon. Counts are small `hero` pills |
| Rail (collapsed) | A slim pill 4rem wide of 2.25rem round icon buttons with tooltips (tooltips only here); labels are clipped and faded, group names are gone (a hairline sits in the same height the group name had); every item is its icon with a tooltip; **Every icon keeps its exact x and y in both states**: the panel has a constant 0.875rem inset and every row (logo, nav, account) has a fixed 2.25rem icon slot, so icon centres sit 2rem from the panel edge; group breaks (`GroupBreak`) and the foot border are the same height in both states. **One toggle place, the top row**: expanded, the Collapse button at the end of the brand row; on the rail the logo slot turns into the Expand icon on hover or focus and opens the panel (`aria-label` Expand / Collapse sidebar, `aria-expanded`, ⌘B). **Motion**: width, the content gap and the panel's radius animate 200 ms on `ease-settle`, labels fade (`RowLabel`: `whitespace-nowrap`, clipped, opacity only, so text never rewraps mid-animation); none under reduced motion, none on first load (the cookie state is the initial state). The choice is kept in the `sidebar_state` cookie; windows under 64rem start on the rail |
| 48rem to 64rem | The rail (the sidebar may be opened wide, ⌘B) |
| Under 48rem | **The app's layout, not a squeezed dashboard:** the floating glass bottom tab bar with the four tabs and the round New entry button; there is no hamburger and no sidebar sheet: the bottom bar, the header's bell and the account menu (avatar; Settings, theme, sign out) carry everything, and the rest is reached from Accounts (Cards), Plan (Budgets, Trends, Bills, Weekly recap; Bills and Weekly recap keep the Plan tab marked) and Transactions (Review) |
| Command palette | ⌘K (Ctrl+K) or the Search pill, `Command` (cmdk) with its own filtering (`shouldFilter` off, so live results are never hidden and groups keep their order), loaded on first use. Empty: Actions, Pages (the sidebar's list), Settings. With text: Search ("Search transactions for ..." plus up to 5 live matches from 2 characters, 200 ms debounce, one quiet "Searching…" or "Couldn't search transactions" row), Your accounts, Your categories, Your bills, then Actions, Pages, Settings. Every figure goes through Hide balance. One file per group in `components/navigation/command-palette/`; matching and search rules in `utils/palette-search.ts` |
| Admin console | `/admin` pages live in the main shell like any page: no menu of their own. The header shows an "Admin" line, the page's title, one line of purpose, and its main action (`AdminActions` portals it into the header's actions slot) |
| Home hero row | On 64rem and up one fixed fluid height (`lg:h-[clamp(26rem,32vw,32rem)]`) that the real hero, its skeleton and the side column share, so loading moves nothing; below 64rem it stacks naturally. Never let the right column's data set the row's height |
| Grids | Every row of cards stretches to equal height and no card ends in a large empty block: empty states carry real content and a button (a Plan invite, "Add a bill") |
| Every page | `PageHeader`: an optional eyebrow line (Home: the date), the title in Bricolage (`text-title1`), an optional subtitle, the page's actions, an ember "New entry" button from 48rem (`showNewEntry`, default on; opens the shell's New entry dialog; hidden on phones, which have the bottom bar's +; the admin console turns it off; Home's own header has none), the notifications bell (`HEADER_BUTTON`, 2.75rem), then the account button at every width (avatar and chevron, the name from 64rem, as on Home; no hamburger). **Its layout follows the header's own width (container queries, so an expanded sidebar counts), never the window.** The header element is the query container and its grid is an inner div (a container can't query itself). Two action props: `actions` (wide controls: a `PeriodStepper`, a `RangeToggle`) and `compact` (buttons that can fold to an icon: Add, Edit, Confirm all, Hide balance; use `HeaderAction`, whose label goes `sr-only` and which becomes a 2.75rem square under 42rem; Admin pages portal theirs into the `compactSlot`). Under 42rem (phone): row one is the back chevron and, at the trailing edge, `compact`, the bell and the account avatar; the title takes the next row whole; `actions` take one row under it. From 42rem (stacked): the title block full width beside the bell, one row under it with `actions` then `compact`, labels back. Single row (title, actions, `compact` and the bell, the actions right-aligned in one row) from 48rem, or from 64rem when the page passes `wide` (Plan: stepper plus two labelled buttons); those widths keep the title at 20rem or more, so **the title and subtitle never wrap into a narrow column**. A pushed page passes `back` (Review back to Transactions, Account detail back to Accounts with its name as the title and Edit in `compact`, Bills, Trends, Weekly recap, Credit cards, Notifications): a round chevron at the leading edge, never in the actions; no hand-built "‹ Back" link |
| Page frame | `app-backdrop` (base `bg` plus the warm top glow), `app-page` content from the sidebar to the right edge, filling the width up to 110rem, start-aligned |

Rules:
- Destinations are defined once: `components/navigation/nav-items.ts` (web: `NAV_GROUPS` (the sidebar, via `sidebarGroups()`), `MORE_GROUP`, `ADMIN_GROUP`, `navGroups()` (the palette: all of them), and the four phone tabs `TAB_ITEMS`; the sidebar, the palette and the bottom bar all read it) and the tab list in `lib/shared/app_shell.dart` (Android). Add a section there, not in a component.
- Keep existing paths when a screen is renamed (web `/overview` is Home, `/weekly-review` is Weekly recap, `/recurring` is Bills); a moved path stays as a redirect.
- The New entry content and sign-out come from features through the `_app` route (web) or the routes (Android); the shell stays feature-free.
- Menus and dialogs that aren't visible at first paint load on first use (the user menu, the New entry dialog, the command palette).

## 8. Components

Use what exists before building something new. Web builds from shadcn primitives (add them with `pnpm exec shadcn add <name>` in `apps/web`, then restyle to tokens).

| Need | Web | Mobile |
|---|---|---|
| Button | `Button` (`default` = monochrome pill, `secondary`, `outline`, `ghost`, `link`; `size="lg"` for the main action; `default` size for every page-level action, `sm` only inside a dense row) | `Button` (`primary`, `secondary`, `text`) |
| Text field | `Field` + `FieldLabel` + `Input` + `FieldError` (shadcn) | `TextField` (label, error, `secure`) |
| Password | `AuthField` + `PasswordToggle` | `TextField secure` |
| Choose one from a list | `NativeSelect` (`field`, `inline`, `pill`): the browser's select with our chevron and one height; never a bare `<select>` | `ListRow` + sheet |
| Row actions (•••) menu | `ActionMenu` (`components/ui/action-menu.tsx`, over the shadcn dropdown): 44 px trigger, 44 px rows, 18 px icons, destructive last under a separator, a disabled item says why; never a bare `DropdownMenu` for actions | `AppMenuButton` / `showAppMenu` (`lib/shared/menu.dart`); never `PopupMenuButton` |
| Data table | `Table` (`components/ui/table.tsx`, hairline rows, scrolls sideways inside its card), sortable header `SortHead` and `TablePager` in `features/admin`; a card around it, a state for loading, empty, no results and error; hide low-priority columns below `sm`/`md` instead of squeezing | — |
| Search and pick people (combobox) | `Command` (`components/ui/command.tsx`, shadcn over cmdk, `shouldFilter={false}`): the list is inline (no floating layer, a click never steals focus), results from a term-keyed query that keeps the last answer, chips in the same box, Backspace removes the last chip, Esc closes only the list (`PeopleCombobox`) | `ListRow` + sheet |
| Stat tile and strip | `StatTile` (`components/layout/stat-tile.tsx`) in a `StatStrip` (`components/layout/stat-strip.tsx`, `auto-fit` columns of 12rem; `phoneCols` 2 or 3 keeps compact tiles side by side on a phone): a small label with an optional icon, one figure (`text-title1`, tabular; `tone` ink, expense, income), one line saying what it counts (or a `trend`) and, with `to`, linking to where to act. `state="loading"` is the same height as ready (transparent text cut into bars, so a skeleton never shifts the page); `state="error"` says "Couldn't load this." with Retry, never a zero; `density="compact"` is for three across a phone. Used by Home, Accounts, Credit cards, Bills, Weekly recap and every admin page; never a hand-built tile | — |
| Figures under a hero or chart | `FigureList` (`components/layout/figure-list.tsx`): label (`text-footnote`) over figure (`text-headline`, Inter, tabular) in a `dl`; `onHero` for a hero surface (Trends) | — |
| Filter row | `Toolbar` (`components/layout/toolbar.tsx`): a `Card` with list padding and a wrapping flex row, with a group label; every filter, search or tabs row above a list (Transactions, Accounts, Categories, Review, Admin). A toolbar with several controls puts them in `ToolbarControls` (`components/layout/toolbar-controls.tsx`): under 56rem of toolbar width the search takes a row and the segment and selects share ONE sideways-scrolling row under it (snap, no scrollbar on touch, the next control peeking out); from 56rem they join the toolbar's row. Pill selects and buttons are at least 2.75rem on touch (`pointer-coarse:`) | — |
| Chart | `DayChart` (hand-drawn SVG in a fluid viewBox, as the Trends page does; no library): bars per day, stacked for more than one series, tokens as fill classes, the last day in the ember, a one-sentence `aria-label`, a visually hidden table, labels for the first and last day and the top of the scale. Wrap in `ChartCard` (title, headline figure, loading and error in the card's shape). Scaling lives in `utils/chart.ts` | — |
| Status pill | `StatusPill` (`Badge` plus icon): always words ("Waiting: quiet hours until 08:00"); the tone (ok, wait, quiet) only picks the look | — |
| Small label | `Badge` (`neutral`, `accent`, `outline`): always words, never colour alone | — |
| Whole-form message | `InlineMessage` (`components/feedback`) | `InlineMessage` (`components/ui`) |
| Text field | `AuthField` (InputGroup) | `TextField` (label above, optional `icon`, ember focus border) |
| Card | `Card` (`components/layout/card.tsx`): `padding="content" \| "list" \| "none"`, `as="section" \| "div" \| "article"`; flat, `rounded-lg` | `Slab` |
| Card header | `CardHeader` (`components/layout/card-header.tsx`): `h2` title, a count after it, `meta` and one `TextLink` action at the end | `SectionHeader` |
| Text link | `TextLink` (`components/ui/text-link.tsx`): link or button, `tone` default, home, plan | `Button` `text` |
| Segmented switch (a choice) | `Segmented` (`components/ui/segmented.tsx`, `sm` / `md`, radiogroup keys from `useRadioKeys`): range, type, week start, app controls; `KindSwitch` (`components/pickers`) is Spent / Received / Moved | `SegmentedControl` |
| Segmented switch (page views) | shadcn `Tabs`, restyled to the same pill (`AuthModeSwitch` overrides its look) | `SegmentedControl` |
| Period stepper | `PeriodStepper` (`components/layout/period-stepper.tsx`): previous, label (`aria-live`), next in a pill track; in `PageHeader` actions (Plan month, Weekly recap week) | — |
| On/off setting | `SwitchRow` (`components/ui/switch-row.tsx`, on `Switch`): label, hint, switch | `Switch` |
| Progress or usage bar | `Meter` (`components/ui/meter.tsx`): tones, pace `marker`, `onHero` | — |
| Settings section | `SettingsGroup` (`components/layout/settings-group.tsx`): a padding-free `Card` with a focusable `CardHeader`; every titled Settings section (money, region, notifications, appearance, ...) uses it | — |
| Form with pinned button | — | `PinnedActions` |
| Bottom sheet (every drawer) | Dialog (bottom sheet on phones); the detail sheet (`DetailDialog`) dims the page lightly (`bg-black/20`, no blur) so it stays readable beside the right-hand sheet | `AppSheet` (old `showAppSheet`: card colour, top radius 32, 36×5 grabber, 48 header with Cancel / title / action, black 54% scrim, 94% tall or sized to content, drag down to close). Route sheets (New entry, account form) are transparent-modal routes drawing `AppSheet` |
| Grouped rows, section titles, raised cards | — | `GroupedSection`, `ListRow`, `RowIcon` (tinted 32 circle), `SectionHeader`, `DayHeader`, `Slab`, `LedgerRow` (old app's measurements) |
| Shake on error | `animate-[shake_380ms_…]` | `Shake` |
| Toast | `toast()` from sonner (lazy-loaded) | `Snackbar` (one action, like Undo) |
| The bold surface | `HeroSurface` (the theme-following hero card surface), used by `HeroCard`, the Home and Plan heroes and the landing privacy band | `HeroCard` (`HeroCard.decoration` for a small drawn piece) |
| Brand | `BrandMark` (flat graphite tile), `BrandLockup` | `BrandMark` |
| Category icon | `CategoryToken` | `CategoryToken`: tinted like the old app (colour at 15%, glyph in the colour), circle on rows, rounded square as a tile |
| Account card (drawn) | `CardFace` (`features/accounts`), colours from `cardFaces` tokens | `CardFace`, `WalletPager` |
| Money | `formatMoney` (paise), `formatWhole` (whole rupees) from `@trace/shared/money`; `signedAmount(type, amount)` from `@trace/shared/money-display` for a payment with its direction | `formatMoney` |
| Theme switch | `ThemeToggle` (landing, auth); account menu and Settings in the app | Follows the system |
| Page frame | `AppShell` (sidebar, palette, bottom bar) + `PageHeader` | `TabShell` + `LargeTitleScreen` |
| Home (web, Home redesign) | A dashboard in a container (`@container`): the greeting row (`DashboardHeader`: title, one-line summary, search, date chip, bell, avatar), then three rows of `Panel`s (`components/layout/panel.tsx`, `panel` utility: card fill, `radius-panel`, hairline plus top highlight). Row 1: `SpentMonthCard` (the hero: eye, Spent this month figure with "of" the plan, an under/over pace chip (Android's words: "₹X under pace", amber "over pace", never red), a hand-drawn `SpendChart` of the month in ember against the plan's dashed line with a dot and tooltip, New entry / Move money / Review / more; no net worth on Home), `StatGrid` (Left today in ember, Spent this week (a sentence against the same point last week, no percent chip, as Android), Received, Bills still due) and `TotalSpentCard` (hand-drawn stacked bars). Row 2: `CategoryDonutCard` (Month / Year), `BudgetsCard`, `QuickAddCard` (really creates the entry through `useTransactionSave`). Row 3: `ActivityCard` (table with tabs, search, to-review row highlighted, scrolls sideways inside the panel) beside `AccountsCarousel` (stacked cards: front shows all, back cards a name and amount; arrows, dots, "1 of N", arrow keys; the glide stops under reduced motion) and `WeeklyLimitCard` (40-segment meter). Columns go 3 from a 60rem container (`@min-[60rem]`), 2 below, with the Spent this month card, the tile grid, Total spent and Quick add spanning both columns so no panel is orphaned, and 1 on phones. Recent activity is a list below the `@3xl` container and a table from `@3xl`. Empty states in panels use `EmptyState layout="bare"` (no inner box, outline button). The Total spent bars stack spent (ember) at the bottom and kept (ink) on top, with tooltips clamped inside the panel. Account back cards show name and amount only; decorations sit only on the front card. Each panel loads and fails alone (`PanelState`: skeleton after 300 ms, error with Retry). Hidden, never faked: the donut Week range, a Received delta, the sidebar review amount. Hide balance (the eye in the Spent this month panel on Home) masks every figure, the header summary included | `Panel`, `PanelState` |
| Empty state | `EmptyState` (`components/feedback`; `layout="inline"` for a one-row empty inside a panel: icon tile, title, body, action). Icons sit in `IconTile` (one colour, `link`); `NotFound` and `PageError` use the same tile and keep their own error role. Never a hand-built empty or a plain `<p>` in a card | `EmptyState` (`components/ui`) |
| List row (every list of money, accounts, bills, notifications) | `ListRow` (`components/layout/list-row.tsx`): a `size-10` tile (`CategoryToken`, `AccountIcon` or `RowIcon`), `title` (`text-subhead`), optional `subtitle` / `meta` / `amount: { text, tone }` (masked by the row itself under Hide balance, the amount is `tabular text-subhead`), `children` for extra lines, `footer` for a full-width part (a `Meter`), `trailing` outside the press target (an `ActionMenu`, Skip and Add). A button (`onClick`), a link (`to`) or static; `min-h-15`, `px-3 py-2.5`, hover `bg-card2` and a focus ring; `selected` (the row whose sheet is open) adds the ember bar on the edge. Callers wrap it in an `li`; rows inside a content `Card` sit in a `ul` with `-mx-3` so the tiles line up with the header. `cells` (max 3, the same count in every row of a list) are quiet ledger columns between the title and the amount that show only when the list's container is 48rem or wider (`@3xl`; `Card padding="list"` is the `@container`); the `subtitle` then hides, so it holds every fact the cells hold. `dense` (Transactions) makes the cells fixed widths with the title taking the slack, and `ListGroupHeader rail` turns the day header into a `DAY_RAIL` column beside its rows (title over total), so a day with one row is one row tall (`SkeletonRows` takes the same `dense` and `rail`); a wide page may add a sticky aside from `xl` (Transactions: the month's figures and "Where it went"), hidden below it. The amount column is a fixed `11rem`, right-aligned, so amounts and group totals end on one edge. When some rows have a `trailing` part (Bills: Skip and Add on due rows) pass every row `trailingWidth` (a full `@3xl:w-*` class): each row then reserves that slot on a wide list (an empty `aria-hidden` one without `trailing`, none on a phone), and the group header and `SkeletonRows` (`endGutter`) take the matching `@3xl:pr-*` (slot + 1rem). **A row spreads information across columns; it never leaves just two items at opposite edges.** A list whose rows have only a title and an amount gets a `max-w-[48rem]` card at the start instead. **No dividers** between rows (hover and spacing tell them apart); never re-draw a row by hand | `ListRow` |
| Tinted icon tile | `RowIcon` (`components/layout/row-icon.tsx`): a `size-10` circle, tones `neutral`, `ink`, `ember`, `sea`; for rows with no category or account (Needs you, Home bills, notifications) | `RowIcon` |
| Group heading in a list | `ListGroupHeader` (`components/layout/list-group-header.tsx`): `id`, title, count, a masked `total`; `sticky` for long groups (Transactions, Review, Notifications). One list = one `Card padding="list"` with its groups under these headers (Transactions, Review, Notifications, Bills, Accounts), never a card per group | `DayHeader` |
| Loading rows | `SkeletonRows` (`components/feedback/skeleton-rows.tsx`): the `ListRow` box exactly (`size-10` circle, `min-h-15`, same gaps); `groups={[4, 3]}` adds group headers. `SkeletonText` (`components/ui/skeleton-text.tsx`) cuts a bar from transparent real text, so a skeleton built inside the real wrappers and `text-*` classes is exactly as tall as the real content; every Home skeleton does this and shares boxes with the real card (`HERO_CLASS`, `MINI_CARD_FRAME`) | `SkeletonRows` |
| Avatar | `UserAvatar` (flat disc, hairline, initial in `ink2`) | `ProfileAvatar` |

After `pnpm exec shadcn add`, change its `import { cn } from "cn"` to `@/lib/utils`, and answer **no** to overwriting our restyled primitives.

Adding a component:
1. Place it per [structure.md](structure.md): shared goes in `components/`, single-feature in `features/<f>/components/`.
2. Use tokens only.
3. Give it a label when an icon or colour carries meaning.
4. Make sure it works in light and dark, at 200% text, and at phone width.

## 9. States

Every data view and flow designs its empty, loading, error, offline, slow-network, no-results, permission, session-expired, validation and success states. The full rules, timings and copy are in [states.md](states.md). In short:

| State | Pattern |
|---|---|
| Loading | Skeletons shaped like the content after 300 ms, shown at least 500 ms; spinners only inside buttons |
| Empty | Why it's empty, plus one action to fill it; a variant per cause |
| Error | Smallest scope that failed; what happened, what to do, Retry, and a reference; never blame the person |
| Offline | Keep what's loaded, with a banner on top; never a blank "no internet" page |
| Disabled | 50% opacity, still readable, with a reason when it isn't obvious |
| Focus | Visible ring (`ring-ring/40`, the ember) on every interactive element |

## 10. Forms

- Rules come from `@trace/shared` (zod schemas), so web, mobile and server agree.
- **Validation:**
  - Validate on blur or submit, not on every keystroke while someone is typing.
  - Server errors map with `authFormErrors`: per field when the API sends `issues` or a known code, otherwise one `InlineMessage`.
  - Focus moves to the first field with an error.
- **Labels and inputs:**
  - Labels sit above fields, and every field has one.
  - Use the right input type and `autoComplete` (email, new-password, current-password, name).
- **Submit:** the button stays enabled until pressed; while submitting it shows progress and ignores repeat taps ([states.md](states.md#9-form-validation)).
- **Wording:** messages say how to fix the problem ("Use at least 10 characters").

**Sign-in and sign-up** (the pattern every account form follows):
- **Look (mobile): two looks, picked by the `auth_look` app control (ADR 0020), each exactly one mock-up, never mixed.** `AuthLayout` renders the chosen one, and the screen keeps it while open.
  - **`dark` (C, "dark premium", default):** always dark whatever the system setting (`SchemeContext` forced to dark, light status bar). Graphite gradient with ember light top right, slate light bottom left, and an even grid of faint dots (10 pt, white 7%; `AuthBackdrop`). A big left-aligned greeting or question (`largeTitle` at 38, "Welcome / back."). `TextField glass` fields straight on the ground: solid `card` fill (the dot grid never shows through) with a white 12% hairline.
  - **`sheet` (D, "light with sheet"):** follows the system theme. The tilted graphite "spent this month" card with ember rings fills the top (`AuthVisual`, smaller on sign-up steps). A `card` sheet joined to the bottom edge (rounded top only, grab handle) holds a `title2` heading, placeholder-only fields (`hideLabel`; the label still names the field for screen readers), the main button and the mode link.
  - **Both:** brand mark (or back chevron) top left; segmented step progress on sign-up. The main button is the primary, pinned above the keyboard, with the mode link under it.
  - **Sign in:** both fields on one screen, so a password manager fills them together.
  - **Create account:** one question per step (name, email, password) with segmented step progress in the top bar, Continue above the keyboard, steps slide in (`FadeInRight` / `FadeInLeft`), Android back steps back. A server error jumps to the step of its field (`utils/sign-up-steps.ts`). The email step checks the address is free (`POST /api/auth/sign-up/check-email`) and, if taken, offers "Sign in with this email".
- **Switching modes:** a text link under the main button ("New to Trace? Create account"); on mobile the email carries across. Web keeps its pill switch and two URLs.
- **Fields:**
  - Web: a label above an input group with a leading icon (`AuthField`, shadcn InputGroup).
  - Mobile: a short label above a 56-tall `md` squircle box with a hairline border and a placeholder; on focus a 1.5 pt ember border, no glow (expense colour on error). No leading icons on auth fields (`TextField`).
  - Squircle borders are drawn as two filled shapes (outer in the border colour, inner in the fill), never a centred stroke, so every side renders the same width on Android. Every background SVG uses `viewBox` + `preserveAspectRatio="none"` sized from layout: Android draws SVG into a bitmap of the view's real pixel size, and without a viewBox the last pixel row (the bottom border) can be cut off.
  - Both: show/hide on passwords.
- **Password rules** are shown before submitting and **tick live** as you type (`passwordChecks` in `@trace/shared`, the same rules as the server). There's no confirm-password field.
- **A failed attempt:** the form **shakes** (380 ms; not under reduce motion), the email is kept, the password is cleared, and the message is a calm warning (`InlineMessage warn`), not a red box.
- **Mobile:** the main button is **pinned above the keyboard** (`PinnedActions`), as on the original Connect screen. The keyboard's return key moves to the next field and submits on the last.
- **Web only:** a trust list under the form (messages stay on the phone, no bank logins, one account everywhere). Mobile drops it to keep each step to one question.
- **Autofill hints:** email `username`, passwords `current-password` or `new-password`.
- **Autofill highlight (Android):** the system's yellow highlight is square and spills past squircle corners. Keep inputs inset from the box so the rectangle stays inside it.

## 11. Motion

- **Tokens (mobile, `apps/mobile/lib/shared/motion.dart`, the only source):**
  - Durations: `fast` 150 ms (press, fade, a menu or dialog leaving, a tab changing), `base` 300 ms (in-place change, a menu or dialog arriving), `slow` 520 ms, `open` 350 ms (a sheet or page arriving), `close` 220 ms (a sheet leaving: quicker than arriving).
  - Curves: `enter` (Material 3 emphasized decelerate) for anything arriving, `exit` (emphasized accelerate) for anything leaving, `settle` (no overshoot) for change in place, `spring` only after a flick. No literal `Duration(milliseconds: ...)` for an open or close; every duration goes through `Motion.of(context, ...)`.
- **What opens how (mobile):**
  - Page push: Material 3 fade-forwards (Android 14+ look) plus the system predictive back, `lib/theme/page_transitions.dart`, 350 ms. Chosen over iOS slide because it is what Android users expect, it keeps the old page in view (no hard cut) and moves little (cheap, no layout shift).
  - Bottom sheet (`showAppSheet`): slides up on `enter` over `open`, leaves on `exit` over `close`, drag handle on top.
  - Dialog (`showAppDialog`, never `showDialog`): fades and grows from 90% on `enter` over `base`, leaves with a `fast` fade.
  - Menu (`showAppMenu`): fades and grows out of the button's corner on `enter` over `base`, leaves over `fast`.
  - Single-choice tabs and segments: every one (dock, side rail, `SegmentedPills`, `KindSwitch`, `TypeSwitch`, `ActivityKindSwitch`) uses the gliding pill from `apps/mobile/lib/shared/glide_pill.dart` (`GlideSegments`): the selected fill is ONE pill that glides on the spring, stretches a little mid-travel and can be dragged with a haptic tick per segment (the choice changes on release). Never swap the fill between segments and never fade it; labels stay put and only change colour or weight. A new tab or segment control reuses it. No glide on first build; instant under `Motion.reduced`.
  - Tabs: the page switches at once, no fade, no slide (`TabStack`); only the dock pill glides from the old tab to the new one on its spring (the old app and iOS do the same). All tabs stay alive; no Opacity or Transform around a page, ever.
  - Rows and buttons: the native ink ripple over a soft highlight (the theme's `splashFactory`), and `Pressable` scales cards and buttons on touch-down, so a tap answers on the first frame.
  - Tabs and segments (everything on `GlideSegments`, the dock, the rail and the collapsed pill): no ripple, press or hover tint (`NoSplash`, transparent colours); the gliding pill is the only press feedback, and keyboard focus keeps a faint `focusColor` ring.
- **Behaviour:**
  - Respond on touch-down: buttons scale to about 0.97.
  - Entrances fade and rise slightly. Figures grow or count to their value, and bars grow from the baseline, left to right.
  - Motion never moves content after it lands: animate opacity, transforms and overlays, not the size of what the layout depends on (`test/helpers/no_shift.dart`). Keep the animated subtree small (`FadeTransition`, `AnimatedBuilder` around the leaf), no work in build per frame.
- **Reduce motion:**
  - Web: a global `prefers-reduced-motion` rule.
  - Mobile: `Motion.reduced(context)` (the system "remove animations" flag, the transition animation scale being 0, which some phones also set in battery saver). Only then `Motion.of` returns zero: sheets, dialogs and menus appear at once, tabs switch at once, a page push is a short fade, loops hold their final frame. Never gate on anything else. Tested in `test/motion_test.dart`.
- **Haptics (mobile):** only on meaningful moments (`Haptics.select`, `success`, `warn`), never on scroll.

## 12. Icons and imagery

- **Lucide** everywhere (`lucide-react`, `lucide-react-native`), stroke 2–2.4.
- **Decorative icons** get `aria-hidden` (web) or `importantForAccessibility="no"` (mobile). Icon-only buttons need a label.
- **Brand mark:** drawn in code (SVG), never a bitmap, except the native splash PNG, which is rendered from the same SVG.

## 13. Accessibility checklist

- [ ] Contrast at least 4.5:1 for text (tested tokens only).
- [ ] Every control is reachable by keyboard (web) and has a visible focus ring.
- [ ] Touch targets at least 44.
- [ ] Labels on all inputs and icon buttons; errors announced (`role="alert"` / `accessibilityLiveRegion`).
- [ ] Works at 200% text (mobile) and with browser zoom (web).
- [ ] Reduced motion honoured.
- [ ] Meaning never depends on colour alone.

## 14. Copy and voice

- Plain, short and friendly; second person ("your money").
- Say what the person gets or should do; no jargon ("session", "token", "API") in the UI.
- Indian context:
  - Show money as ₹ with Indian digit grouping (₹1,23,450): `Intl.NumberFormat("en-IN", { style: "currency", currency: "INR" })`, through one shared formatter: `formatMoney` in `@trace/shared/money` (`whole: true` for hero figures). Negatives use the U+2212 minus ("−₹250"), never "−₹0"; don't add a sign by hand to a value that can be negative.
  - **Never add a sign by hand** ("−" + amount, "+" + amount): a payment's figure is `signedAmount(type, amount)` ("−₹250.00" expense, "+₹250.00" income, a transfer unsigned, a zero unsigned). A day's net is `signedAmount` of its direction, an account's balance `signedMoney`.
  - **Paise or whole:** one payment in a row (transactions, bills, biggest payments, review) shows paise ("₹349.00", `formatMoney`); totals, tiles, heroes, plan lines and budgets show whole rupees (`formatWhole`). Never a local `const money = ...` helper.
  - **Mobile applies the same rule through one helper** (`balanceText`, `cardBalance`, `balanceAmount` in `lib/core/money_display.dart`): a balance reads the same on Home, Accounts, the pickers and Review. The web still shows a bank account's balance with paise on the Accounts rows (`account-row.tsx`) and a card's on the account detail; mobile does not.
  - **Under ₹1 and figures that add up (Android app, `wholeOrSmall` in `apps/mobile/lib/core/money_display.dart`):** a figure rounds to whole rupees, except a non-zero value that would round to ₹0 keeps its paise ("₹0.40", "−₹0.20"), so nothing non-zero reads ₹0, loses its sign or reads settled (a card is settled only at a raw 0). A screen that shows parts and a result (net worth and its legend, a budget's spent, limit and left) rounds each part first and derives the result from the shown parts, so the line adds up; TalkBack says the same figure the screen shows.
  - A credit card's balance never shows a sign: `cardFigure` / `cardFigureText` in `@trace/shared/money-display` give "₹22,601 owed", "₹500 in credit" or "₹0". Other accounts use `signedMoney`. `packages/shared/src/money-golden.json` pins every case for web and Android.
  - Dates are day-first.
- Errors don't blame: "That email and password don't match", not "Invalid credentials".

## 15. Changing the design system

| I want to… | Edit | Then |
|---|---|---|
| Change a colour, radius, spacing or the type scale | `packages/ui-tokens/src/index.ts` | `pnpm --filter @trace/ui-tokens gen`, then `pnpm test` (contrast plus freshness). A new type step also needs its `--text-*` lines in `apps/web/src/index.css`; `cn` picks it up from the tokens |
| Change how a shadcn role maps | `apps/web/src/index.css` | Check light and dark |
| Restyle a web primitive | `apps/web/src/components/ui/*` | Check every variant |
| Add a font weight | Fontsource import (web); `fonts:` list in `apps/mobile/pubspec.yaml` (mobile) | Keep within the bundle budget |

## Before you merge UI

- [ ] Tokens only: no raw colours, no pixel widths or font sizes (web).
- [ ] Light and dark checked; 360 px and wide screens checked (web); 200% text checked (mobile).
- [ ] States designed per [states.md](states.md#checklist).
- [ ] Accessibility checklist (section 13) passes.
- [ ] Mobile matches the original screen, or the difference is noted.
- [ ] First-load JavaScript is within budget (`pnpm --filter @trace/web build`).
