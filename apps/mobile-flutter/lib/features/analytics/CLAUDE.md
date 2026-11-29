# Analytics
Purpose: where the money went, on the phone: a range switch, what was spent and how it compares, spending over time as bars you can read with a finger, categories ranked, top merchants and a few plain sentences.

## Files
- analytics_screen.dart: `AnalyticsScreen` (Plan > Analytics) on `DetailScaffold`: range pills (`rangeLabel`: "Oct", "Sep", "3 months", "Year"), the hero `Slab` (spent, a change chip, money in, left over, a day), the chart card with a "Show values" table, the category card, top merchants, "In short". Skeletons, a designed empty state, an "Update the server" state and a retry on failure.
- spend_chart.dart: `SpendChart` (custom painter: bars grow in once from the baseline, the biggest bar is gold, press and drag reads a bar with a tick, tap the lit bar to let go; one adjustable element for TalkBack), plus the pure helpers `compactRupees`, `barWidth`, `barGap`, `barIndexAt`, `labelStep`.
- category_bars.dart: `CategoryBars` (ranked bars with the figure and share written out, tap to light a row and dim the rest) and the pure `categoryRows` (top six and an "Other" row so the rows add up).
- Data: `lib/core/analytics.dart` (`AnalyticsRange`, `planFor`, `buildAnalytics`, `topMerchants`, `analyticsProvider`, `merchantsProvider`) and `lib/core/api/stats_api.dart` (`StatsApi`, `parseStats`, `MonthRef`).

## Talks to
- Web API: `GET /api/integrations/stats?month&year[&months=2026-9,2026-10]` (`src/app/api/integrations/stats/route.ts`, `src/lib/stats-service.ts`: totals, top ten categories, `daily`, and `history` for the months asked) and `GET /api/integrations/transactions` (expenses of the window, for merchants).
- Route: `/plan/analytics`, a child of the Plan branch on the root navigator; the Plan entry's `route` is set in `lib/features/plan/plan_screen.dart`.
- Realtime: the `transactions` event invalidates `analyticsProvider` and `merchantsProvider` (`realtime_dispatcher.dart`).

## Rules and gotchas
- Amounts are paise. "This month" is the days so far; it is compared with the same days of last month (a second stats call for last month's `daily`). "Last month" is compared with the month before. "3 months" and "Year" are the last 3 or 12 whole months that have ended, compared with the 3 or 12 before them, so a half-finished month never sits next to full ones. The server reads at most 24 months, which is exactly a year and the year before.
- An older server answers 404 or leaves out `daily` or `history`: `parseStats` throws the old-server error (`isOldServer`) and the screen says "Update the server".
- The server returns the top ten categories per month, so a multi-month category total is a little short for small categories; the "Other" row is spent minus the rows shown.
- Merchants are the descriptions of expenses in the window, grouped ignoring case, read in pages of 100 up to five pages; the card says when it was cut.
- The chart: the biggest bar is gold (`colors.amber`); the figure and name above it say the same thing in text, so colour is never the only signal. Non-lit bars drop to 35% while one is pressed. Days that have not happened draw as nothing and stay out of the average.
- Charts are drawn with `CustomPaint`; no chart package. Colours come from tokens and `categoryStyle`; the chart has a spoken summary, steps with swipe up and down, and a "Show values" list as its text alternative.
- Hidden balances (`balanceHiddenProvider`) mask every figure and the axis label; the shape stays.
- At more than 130% text the category and merchant rows put the figure under the name; chart labels thin out with `labelStep`.
- `Slab` does not stretch its content: wrap rows that must span the card in `_fill`.

## Tests
- `test/analytics_test.dart` (month maths and plans, the stats API and old-server handling, `buildAnalytics` for each range, merchants and category rows, chart maths, and the screen at 1x and 2x text in both themes: pills, pressing a bar, TalkBack, hidden figures, empty, old server, failure, loading, merchants).
- `docs/qa-matrix.md` row 104.

## Last changed
PR for ticket 61 (`compactRupees` counts in k, M and B on another base currency, and carries 999.6k to 1M instead of writing 1000k); PR for ticket 61 (the money sign in typed amounts and chart labels follows the base currency, `currencySymbol(baseCurrencyCode)`); Ticket 45 (Analytics).
