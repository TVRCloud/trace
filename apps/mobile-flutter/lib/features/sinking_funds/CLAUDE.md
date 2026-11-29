# Sinking funds
Purpose: money set aside month by month for a cost with a date (insurance, tax, a trip), and the share of income being kept each month.

## Files
- sinking_funds_screen.dart: `SinkingFundsScreen` (Plan > Sinking funds) on `DetailScaffold`: `FundsHero` (a `Slab`: what to set aside each month counting up, saved of target, a `ProgressRing` for every fund together; when all are full it says so and shows what is saved), then one `FundCard` per fund (icon in a ring, saved of target, a status pill with an icon, the due line, your plan or the suggested monthly figure; tap adds money, the menu takes money out, edits or deletes; a full fund goes gold under "Filled" and plays confetti the moment it fills), then the savings rate section. `FundsEmpty`, `FundsSkeleton`, error and "update the server" states.
- fund_sheets.dart: `showFundForm` / `FundFormSheet` (name, amount needed, icon, due date, optional monthly amount with a live hint of what it would take) and `showFundMoneySheet` / `FundMoneySheet` (Add or Take out on a keypad, a ring that shows the result before it is committed; taking out more than the fund holds is refused with words).
- savings_rate_card.dart: `SavingsRateSection` (loads on its own: its failure never hides the funds), `SavingsRateCard` (this month's rate counting up, a trend pill, six months as bars drawn by `RateBarsPainter`, press and slide to read a month with a tick, tap the lit bar to let go; a screen reader gets one adjustable element), pure helpers `rateRange`, `rateY`, `zeroY`, `percentText`, `savingsSummary`.
- fund_look.dart: `fundStatusLook`, `fundDueLine`, `fundMoney` (whole rupees when there are no paise), `monthsUntil`, `previewMonthly`, `fundIcons`.
- Data: `lib/core/sinking_funds.dart` (`sinkingFundsProvider`, `savingsRateProvider`, `sinkingFundsApiProvider`) and `lib/core/api/sinking_funds_api.dart` (`SinkingFund`, `FundsResult`, `FundTotals`, `SavingsRate`, `SinkingFundsApi`).

## Talks to
- Web API: `GET` and `POST /api/integrations/sinking-funds`, `GET`, `PATCH`, `DELETE .../{id}`, `POST .../{id}/contribute` (negative takes money out), and `GET /api/integrations/savings-rate?months=6` (`src/lib/sinking-fund-service.ts`, `src/lib/savings-rate.ts` and the routes under `src/app/api/integrations/`). Every write carries an Idempotency-Key.
- Route: `/plan/funds`, a child of the Plan branch on the root navigator; the Plan entry and its live tile (monthly set-aside and a ring) are in `lib/features/plan/plan_screen.dart`.
- Realtime: a `sinkingFunds` event reloads an open `sinkingFundsProvider`; `sinkingFunds` or `transactions` reloads an open `savingsRateProvider` (`lib/core/realtime/realtime_dispatcher.dart`).
- Imports `amountInput` from `lib/features/goals/goal_sheets.dart` and the bar helpers (`barIndexAt`, `barWidth`, `labelStep`) from `lib/features/analytics/spend_chart.dart`.

## Rules and gotchas
- Amounts are paise. The progress fields (remaining, percent, months left, suggested monthly, status) come from the server and are shown as given; the only maths here is the hint under the monthly field while typing (`previewMonthly`), which is replaced by the server's figure once saved.
- The server never lets a fund go below zero and applies one idempotency key once. Contribute is sent as one signed amount; a retry after a dropped connection reuses the same key.
- After every write the list is asked for again, because a change moves the totals.
- Clearing the monthly amount sends `monthlyAmount: null` (not 0): the server's suggestion shows again.
- The savings rate is a fraction (0.25) or null in a month with no income: a dot on the zero line and "No income recorded in <month>", never 0%. A month that spent more than it earned hangs below the zero line and is worded "More spent than earned"; the sign and the words carry it, not the colour alone.
- Bars are one colour for kept and one for overspent, the current month at full strength and the others receded; no number on every bar, the readout names the pressed month.
- A plain 404 (no `NOT_FOUND` envelope) is an older server: "Update the server" and no second message from the rate section (`isOldServer`).
- Completion creates a `goal_reached` alert on the server (shown in the alerts inbox); nothing extra to do here.
- Emoji in the icon rings are drawn at a fixed size: they do not grow with the text setting.
- The due date is a UTC day: sent as `DateTime.utc(y, m, d)` and read back from its UTC parts as a plain calendar day. The server counts months in UTC, so a local-midnight instant (1 Dec in India as 30 Nov 18:30Z) made `suggestedMonthly` a month short.
- The due-date picker's first date is the earlier of today and the fund's own due date, so editing an overdue fund does not trip the picker's assertion.
- `sinkingFundsProvider` and `savingsRateProvider` are auto-disposed: the realtime dispatcher only refreshes what `exists`, so a closed screen stops refetching.
- The fund sheets mask the read-only amounts and hints (saved, left, suggested) when balances are hidden. The editable fields (target, monthly, the amount being typed) show what the person is editing, since they typed it: in edit mode they are prefilled and not masked. Errors use `ApiException.plainMessage` and the sheets catch every error, not only `ApiException`. A validation answer on add or take out reads "That is more than a fund can hold" only when the local numbers (saved plus the deposit past `maxFundPaise`) say so; otherwise "That didn't go through. Refresh the fund and check the amount." (a fund emptied on another device fails the same way). Deleting on a server without the routes says to update it (`isOldServer`).

## Tests
- `test/sinking_funds_test.dart` (models, helpers, API calls and keys, screen states, scrubbing the bars, empty, skeleton, old server, rate failure, hidden balances, add and take out money, filling a fund, retry keeps the key, new fund, clearing the monthly figure, delete asks first, realtime, fits at 1x and 2x text in both themes), `test/plan_test.dart` (the Plan tile and route).
- `docs/qa-matrix.md` row 116.

## Last changed
PR for ticket 61 (the money sign in typed amounts and chart labels follows the base currency, `currencySymbol(baseCurrencyCode)`); Ticket 55 (Sinking funds and savings rate).
