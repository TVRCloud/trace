# Trends
Purpose: a pushed page (`/plan/trends`, root navigator over the Plan tab, opened by Plan's Trends tile; wave 3a, ADR 0036 v2): the history of the months. Spec: `docs/research/wave-3-money-plan-v2.md` sections 3 and 4.

## Files
- trends_screen.dart: `TrendsScreen` (`DetailScaffold`): 6 / 12 months `SegmentedPills`, the "Months start on the 25th" note (only when not the 1st), the chart card (range and "so far, N days left", the summary line, chart, legend); the title and summary (`_Heading`) hold the tallest month's height each (measured with `TextPainter`) so picking a month never shifts the page at large text, and `TrendsSkeleton` counts the same two (title with the "so far" note, summary with the savings rate), then the category table and top payees. Keeps the last answer (`_shown`) so picking another month leaves the chart on screen while the table region (an `AsyncView`) loads. States: skeleton, empty ("Trends fill in after your first month." with New entry), one period ("Next month you'll see how it compares."), error with Retry (`AsyncView`), an older server ("Update the server").
- trends_chart.dart: `TrendsChart` (tap or drag selects, haptic tick per bar; x labels as text clamped to 120% and scaled to fit), `TrendsPainter` (stacked rects from the baseline: needs, not sorted, wants, saved; income tick; the selected bar lit in bucket colours (`bucketColor(c, ...)`: needs ink, wants violet (`c.want`), saved green) with an outline, the others neutral steps of `heroBar`; `semanticsBuilder` gives one button node per bar with its spoken summary), `TrendsLegend`.
- trends_geometry.dart: `layoutTrendBars`, `TrendLayout.hit`, `trendMax`: pure geometry (one scale for income and stacks, negative parts floor at 0, bars 3 to 48 wide), tested without a canvas.
- trends_text.dart: every sentence (range, summary, spoken bar and chart, change in words, "usual (N months)"), all take `hidden`.
- category_table.dart: `CategoryTable` (name, figure, usual, change in words, no red; refunds "-₹200 (refunds)"; a tap opens a sheet with the category's months), payees_list.dart: `PayeesList` (not tappable: Transactions has no payee-and-period filter).
- trends_provider.dart: `trendsProvider` (autoDispose family on `(months, period)`), `trendsApiProvider`. Client and models: `lib/core/api/trends_api.dart`.
- trends_skeleton.dart: `TrendsSkeleton` (chart card and tables) and `TrendsTablesSkeleton` (the tables alone, for a month pick), built from the real paddings with lines counted from sample text.

## Talks to
`GET /api/insights/trends?months=6|12&period=YYYY-MM` (`apps/api`, shape in `packages/shared/src/trends-schemas.ts`), `categoriesProvider` (names), `balanceHiddenProvider`, `bucketColor` / `planMoney` / `planSpoken` from `lib/features/plan/plan_look.dart`, `addTransactionFlow` (empty state).

## Rules and gotchas
- Every figure comes from the server; the app only formats. Parsed leniently (missing field reads as nothing; `average` and `change` null means no usual: the column and change words are hidden).
- Hide balance masks every amount, spoken labels included (`hidden` in `trends_text.dart`); the shape stays. `savingsRate` percent is not an amount and stays.
- The current period is last, partial, `savingsRate` null; its label says "so far".
- Months before the first payment (`Trends.recordedPeriods`, by `firstDate`) still draw a bar, but the chart sentence, "usual (N months)" and "Next month you'll see how it compares." count only from the first payment's month.
- No offline cache yet: a failed refresh keeps what was loaded (`AsyncView`), a cold offline start shows the error with Retry. Not wired into realtime: it reloads on entering the screen and on pull to refresh.
- No axis figure on the chart (the selected month's words carry the numbers); colour is never the only signal (legend, spoken bars, summary).
- No layout shift while loading: `trends_skeleton.dart` (`TrendsSkeleton`, `TrendsTablesSkeleton`) draws the chart card and the two tables from the same paddings as the loaded page, with the lines of each text counted from a sample at the real width (the category and payee rows share their room between two flexible columns, like the real ones). The "Months start on the 25th" note lives inside the chart card (never above it). Switching 6 / 12 months keeps the old chart, dimmed and not tappable, until the new answer lands (`_shownMonths`); picking a month keeps the tables dimmed (`keepPrevious`).

## Tests
`test/trends_test.dart` (parsing, geometry, words, screen states, 12 months at 1x/2x light/dark, tap and TalkBack selection, Hide balance), `test/route_table_test.dart`, `test/route_smoke_test.dart`, goldens `trends_*` in `test/goldens/screens/`.
- `test/no_shift_lists_test.dart` (first load, range switch, month pick).

## Last changed
Spacing group 1 (S2): empty-state lines in the category table and payees list sit on the header's left edge (no extra 4).
Design audit T7/T8: the floating "usual (N months)" header is gone (each row says "usual ₹X"; the basis is in the TalkBack label); rows and payees use `rowTitleStyle`.
Review fixes: stack order is needs, not sorted, wants, saved (not sorted never touches saved); 2 dp card gap between parts; legend follows that order and adds "Colours show the selected month".
Design audit K4: bucket colours follow `bucketColor(c, bucket)` (needs ink, wants violet (`c.want`), saved green); past months stay neutral.
Design audit T2: "By category" and "Top payees" are `SectionHeader`s (the extra spacers are gone; the skeleton uses `SkeletonSectionHeader`);
Wave 3a: first version.
- Type: x ticks are `labelSmall` (12), the selected tick w600. Title and summary hold the tallest period's height, so a pick never moves the page.

Group 5 (large text): category and payee rows follow the trailing rule: figures at most 40% of the row up to 1.3x text, under the name past it, so a name is never split; `trends_skeleton.dart` rows mirror it.

Sheets (spacing group 4): the category history sheet drops its own spacer under `SheetHeader` (the header owns the 16).

HIG audit wave 2 (H1, H12, H18): past months are one total bar in `heroBar` (3:1 on the card, no stack); only the selected month stacks in the bucket colours, Wants in `c.want`; the "Colours show the selected month" line is gone (the legend stays for the selected bar); By category rows lead with the category's own `CategoryTile` (no bucket dot) and the months sheet draws the selected month in the category's own colour.

HIG audit wave 3 (H8, H12, H19, P7, W1): Legend, summary line and TalkBack say Received (was Came in); the payee list is "Top places you paid" ("No payments in this period.").
Spacing re-audit (R26): the legend is two balanced rows (3 + 3) when it has more than four entries.

Data freshness (D3): `trendsProvider` also watches `dataVersionProvider` (`core/realtime`), so Trends reads again after the app's own writes while it is open.
