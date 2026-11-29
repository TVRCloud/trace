# Forecast
Purpose: where the balance is heading: the balance at the end of a 7, 30 or 60 day window (or the day it may run out), the balance day by day as a line you can read with a finger, the known payments behind it and the assumptions it rests on, in plain words.

## Files
- forecast_screen.dart: `ForecastScreen` (Plan > Forecast) on `DetailScaffold`: window pills (7, 30, 60 days), the hero `Slab` (balance on the last day, or "You may run short on <day>" with the lowest figure and an alert icon, so colour is never the only signal; the glow is red, amber when the lowest day is under a quarter of today's balance, green otherwise), "Day by day" (the chart card), "Coming up" (known payments, soonest first, five then "Show N more"), "In and out" (money in, money out, daily spending) and a "How this is worked out" disclosure (the server's `assumptions`, or lines made from the inputs). Skeletons, a designed empty state (no accounts, with an Add an account button), an "Update the server" state and a retry.
- forecast_chart.dart: `ForecastChart` (custom painter: the line sweeps in once from the left, a dashed zero line with a zero label in the base currency's sign when the balance goes under zero and that stretch in the expense colour with a soft fill, the lowest day as a gold dot, known payments as small dots on the line; press and drag reads a day with a tick, tap the lit day to let go; the readout names the day and its balance, with its known payment under it; one adjustable element for TalkBack).
- Data: `lib/core/forecast.dart` (`forecastProvider(days)`, `forecastWindowProvider`, `forecastWindows`, and the pure `ChartScale`, `dayIndexAt`, `axisLabelIndexes`, `eventsOn`, `headlineOf`, `tileOf`) and `lib/core/api/forecast_api.dart` (`ForecastApi`, `ForecastData`, `ForecastPoint`, `ForecastEvent`).

## Talks to
- Web API: `GET /api/integrations/forecast?days=N` (web `src/lib/cash-flow-forecast.ts`, `src/lib/forecast-math.ts`; read only; `days` is a whole number 1 to 60). Reads `balanceHiddenProvider`.
- Route: `/plan/forecast`, a child of the Plan branch on the root navigator. The Plan entry sits under Insights and its tile shows the shortfall ("short by <day>") or the balance in 30 days; both read `forecastProvider(30)`.
- Realtime: `transactions`, `accounts`, `loans`, `repayments`, `statements` and `subscriptions` refresh it while a forecast is open (`realtime_dispatcher.dart`).

## Rules and gotchas
- Amounts are paise. Dates are calendar days in the person's time zone (`preferences.timezone` on the server), parsed as plain days, not instants. `points[i].balance` is the balance at the end of that day; the first point is today and its `change` is 0 unless a payment lands on it.
- The starting balance is bank, cash, wallet and savings accounts only; cards count when their statement falls due; money other people owe is not counted. With no accounts the server answers a zero forecast with `inputs.accounts` 0, shown as the empty state.
- An older server answers 404, or leaves out `points`: `ForecastData.fromJson` throws the old-server error (`isOldServer`) and the screen says "Update the server".
- The chart range always takes in zero once any day dips below it (`ChartScale`). The line is neutral ink, not a series colour; red appears only below zero, and the words and the icon on the hero say the same thing.
- Hidden balances mask every figure and the axis; the shape stays.
- At more than 130% text the readout stacks (the day, then its figure), events put the amount above the name, the totals go one under another and the axis shows only the first and last day.
- `Slab` does not stretch its content: wrap rows that must span the card in `_fill`. `AnimatedSize` is wrapped in `_Grow`, which leaves it out under "remove animations" (a zero-duration `AnimatedSize` trips a framework assertion in debug).
- Charts are drawn with `CustomPaint`; no chart package.

## Tests
- `test/forecast_test.dart` (parsing and old-server handling, the request, chart maths, the headline and tile, the screen at 1x and 2x text in both themes, the window switch, pressing and dragging, TalkBack stepping, hidden figures, show more, the disclosure, empty, old server, failure and retry, loading, animations removed, the Plan tile).
- `docs/qa-matrix.md` row 115.

## Last changed
Ticket 194 (the accounts link opens the Accounts tab with `context.go('/accounts')`; `/plan/accounts` is gone);
Ticket 56 (Cash flow forecast).
