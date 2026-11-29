# Budgets
Purpose: monthly budgets by category on the phone: a month ring with the money left, one slab per budget with a glow bar, swipe between months, add, edit, pause and delete.

## Files
- budgets_screen.dart: `BudgetsScreen` (Plan > Budgets) on `DetailScaffold`: month bar, hero slab (ring, money left counting up, spent of planned, a daily pace in the current month), one `Slab` per budget (worst first, paused last) with `GlowBar` and an alert tick, over-limit pulse, skeleton, empty, error and "update the server" states.
- month_swipe.dart: `MonthSwipe` pages months: content follows the finger, commits on distance plus a little momentum, slides out the way the finger went and in from the other side; `go()` does the same for the arrow buttons.
- budget_ring.dart: `BudgetRing`, the hero ring (own painter: solid arc, glow, head dot).
- budget_look.dart: `budgetColor`, `monthLevel`, `daysLeftIn`.
- budget_sheet.dart: `showBudgetSheet`, `BudgetSheet`: the limit as a big figure at the top, a four-across category tile grid (or free text) when adding, an alert level slider with a live ring and the rupee amount it means, carry-over, and when editing: active and delete. Pinned `ProgressButton` (spinner, then a check). Delete has no confirmation: it shows an Undo snackbar.
- Data: `lib/core/budgets.dart` (`budgetsProvider`, `budgetsMonthProvider`, `budgetsApiProvider`) and `lib/core/api/budgets_api.dart` (`Budget`, `BudgetLevel`, `BudgetsApi`).

## Talks to
- Web API: `GET` and `POST /api/integrations/budgets`, `PATCH` and `DELETE /api/integrations/budgets/{id}` (`src/app/api/integrations/budgets/**`, `src/lib/budget-service.ts`).
- Route: `/plan/budgets`, a child of the Plan branch on the root navigator; the Plan row's `route` is set in `lib/features/plan/plan_screen.dart`.
- Realtime: `budgets` and `transactions` events invalidate `budgetsProvider` (`realtime_dispatcher.dart`).

## Rules and gotchas
- Amounts are paise. `limitAmount` is what the person set; `effectiveLimit` adds last month's unspent amount when carry-over is on, and the bar and "left" use it.
- Level: over when spent is above the limit, near at or above the alert percentage, paused when inactive. Every state has words as well as colour.
- One budget per category and month. The server answers CONFLICT for a repeat; creating over a deleted one restores it.
- Each save has one Idempotency-Key: a retry of the same form reuses it, a changed form gets a new one (the server rejects a reused key with a different body).
- A plain 404 (no `NOT_FOUND` envelope) means an older server: say "Update the server", never crash (`isOldServer`).
- The sheet's category cannot change when editing; delete the budget and add another.
- `Slab` does not stretch its content (loose stack): wrap rows that must span the card in `_fill`.
- The over-limit pulse starts when a tile first shows over, including a live update that pushes it over; only the first over tile buzzes (`Haptics.warn`). Skipped under "remove animations".
- Swiping uses its own controller so it can be grabbed mid-slide; the month changes in the provider only once the old month has slid out.
- Deleting a budget is undoable instead of confirmed: Undo adds it again (the server restores a deleted budget on a repeat create) and pauses it again if it was paused. The Undo callback holds the API, the `ProviderContainer` and the messenger, not the sheet, because the sheet is gone by then.
- Picking a tile moves focus to the amount when it is empty. Tiles for categories that already have a budget are not shown.

## Tests
- `test/budgets_test.dart` (levels, API calls and keys, old server, screen states at 1x and 2x text in both themes, swipe, buzz, pace, sheet validation and saving, colour contrast), `test/realtime_test.dart`, `test/plan_test.dart`.
- `docs/qa-matrix.md` rows 86 and 90.

## Last changed
Ticket 89 (Budgets redesign); ticket 92 (sheets redesign); ticket 39 (Budgets).
