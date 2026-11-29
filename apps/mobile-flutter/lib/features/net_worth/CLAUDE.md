# Net worth
Purpose: what you own minus what you owe as one figure with a trend, what it is made of, and a place for the things no account tracks (a flat, a car, gold). Opened from Plan > Net worth.

## Files
- net_worth_screen.dart: `NetWorthScreen` (`DetailScaffold`; range pills, the hero, what you own, what you owe, "Added by you"; skeleton, a designed empty state, an "update the server" state and a retry; pull to refresh), `NetWorthHero` (the figure counting up over a tinted `Slab`, the change in words with an icon, the chart, a Show values list as the text alternative), `ManualAssetsSection` (one `Slab` of rows, or an invitation), `NetWorthSkeleton`, and the pure `changeText`, `netWorthSummary`, `trendTone`, `percentText`.
- net_worth_chart.dart: `NetWorthChart` (a line over a soft area drawn with `CustomPaint`; draws itself in once from the left; press and slide reads a day with a haptic tick every stretch, lift lets go; one adjustable element for TalkBack), plus the pure `chartBounds`, `chartXs`, `nearestPoint`, `tickBucket`, `sampled`.
- breakdown_card.dart: `BreakdownCard` (a stacked bar that fills in once and one row per kind with share and count), and the pure `shares`, `shade`, `countNoun`.
- asset_sheet.dart: `showAssetSheet` over `AssetSheet` (value on the big keypad field, kind chips, name, note; editing adds Remove asset), `assetIcon`, `AssetSheetResult`.
- Data: `lib/core/net_worth.dart` (`netWorthProvider`, `netWorthRangeProvider`, `manualAssetsProvider`) and `lib/core/api/net_worth_api.dart` (`NetWorthApi`, `NetWorth`, `ManualAsset`, `AssetKind`, `NetWorthRange`).

## Talks to
- Web API: `GET /api/integrations/net-worth?range=30d|90d|1y|all` (web `src/lib/net-worth-service.ts`), `GET POST /net-worth/assets`, `PATCH DELETE /net-worth/assets/{id}`.
- Route: `/plan/net-worth`, pushed on the root navigator. Plan has a Net worth tile with the figure and its direction.
- Realtime: `transactions`, `accounts`, `loans`, `repayments` and `netWorth` refresh it if it was opened; `netWorth` also reloads the assets list (`lib/core/realtime/realtime_dispatcher.dart`).

## Rules and gotchas
- The server's `holdings` asset row (Investments, ticket 64) is just another breakdown row: it takes the same one-hue step, a share and a count (`countNoun('holdings', n)` reads "2 investments"). Investments are added on Plan > Investments, not here; the "Added by you" assets list is only the manual assets. Entering the same money as an `investment` account and as a holding counts it twice.
- `netWorthProvider` and `manualAssetsProvider` are auto-disposed (the dispatcher refreshes only what `exists`). Undo after removing an asset keeps one idempotency key made at removal time and passes it on every attempt, so a retry never adds a second copy. Undo takes the `ProviderContainer` and the messenger at removal time and goes straight to the API, then invalidates the assets and net worth providers, so it works (or says why not, for any error) even after the screen is left. Every notifier write that follows an `await` is guarded with `ref.mounted` (the providers are auto-disposed), and a write that reached the server counts as applied. Removing an asset in the sheet holds one key for the removal in sheet state, so a retry after a lost answer is not a 404. Errors use `ApiException.plainMessage`.
- Amounts are paise; the hero and rows show whole rupees. `history` is oldest first and its last point is today. `change.since` is null when only today exists: the hero then says the trend starts today.
- The change percent is dropped when the start was nothing or below, or the move ended below zero (`NetWorth._sensible`): "157%" for ₹32k to minus ₹18k says nothing. The amount stays.
- The trend colour is green up, red down, gold flat, and the direction is also an icon and a word ("Up", "Down"), never colour alone.
- The breakdown bars are one hue in lightness steps, biggest first, because the eight asset kinds cannot be told apart by colour alone (the colour check fails for eight). The rows beside the bar carry the names, shares and counts.
- The chart's x positions follow the real distance in days (`chartXs`), so a week without opening the app is a gap, not a kink. About thirty haptic ticks across the chart whatever the number of points (`tickBucket`). Axis labels live in their own column to the right (52px) and are left out when balances are hidden.
- Removing an asset archives it on the server; there is no restore route, so Undo adds it again with the same details (a new id).
- Every write sends an idempotency key, one per distinct save; a 404 that is not `NOT_FOUND` means an older server (`isOldServer`).
- Changing the range reloads with the old figures still on screen (dimmed).
- Hide balance applies here (`balanceHiddenProvider`): dots, no count-up, no axis labels, "amount hidden" spoken.
- No looping animation on this screen (it would stop `pumpAndSettle`). `Slab` does not stretch its content: rows that must span the card are wrapped in `_fill`.

## Tests
- `test/net_worth_test.dart` (model and the percent rule, API requests and keys, chart maths, breakdown helpers, the words, the screen at 1x and 2x text in both themes: ranges, empty, old server, retry, hidden, Show values, scrubbing with ticks, TalkBack, the asset sheet add, edit, clear note, remove and Undo, retry with the same key, realtime, Plan tile).
- `docs/qa-matrix.md` row 118.

## Last changed
Ticket 64 (the holdings row reads "investments"); PR for ticket 61 (the money sign in typed amounts and chart labels follows the base currency, `currencySymbol(baseCurrencyCode)`); Ticket 54 (Net worth).
