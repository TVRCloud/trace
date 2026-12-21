# Budgets
Purpose: monthly budgets by category on the phone: a month ring with the money left, one slab per budget with a glow bar, swipe between months, add, edit, pause and delete.

## Files
- bucket_header.dart: `BucketHeader`: a bucket's dot, name and subtotal line (Not sorted: spent of the limits in it), shown on the Budgets screen while the split is on (`planProvider(month).split != null`); moved from Plan's `BucketBudgets` (ADR 0037, wave 2.7: one budgets list).
- budgets_screen.dart: `BudgetsScreen` (Plan > Budgets; with the split on the slabs group Needs, Wants, Savings, Not sorted, each worst first; off, or categories not loaded yet or failed: one flat worst-first list, never a false Not sorted) on `DetailScaffold`: month bar, hero slab (ring, money left counting up, spent of planned, a daily pace in the current month), one `Slab` per budget (worst first, paused last) with `GlowBar` and an alert tick, over-limit pulse, skeleton, empty, error and "update the server" states.
- month_swipe.dart: `MonthSwipe` pages months: content follows the finger, commits on distance plus a little momentum, slides out the way the finger went and in from the other side; `go()` does the same for the arrow buttons.
- budget_ring.dart: `BudgetRing`, the hero ring (own painter: solid arc, glow, head dot).
- budget_look.dart: `budgetColor`, `monthLevel`, `daysLeftIn`.
- budget_sheet.dart: `showBudgetSheet`, `BudgetSheet`: the limit as a big figure at the top, a four-across tile grid of the person's own expense categories when adding, an alert level slider with a live ring and the rupee amount it means, carry-over, and when editing: active and delete. Pinned `ProgressButton` (spinner, then a check). Delete has no confirmation: it shows an Undo snackbar.
- Data: `lib/core/budgets.dart` (`budgetsProvider`, `budgetsMonthProvider`, `budgetsApiProvider`) and `lib/core/api/budgets_api.dart` (`Budget`, `BudgetLevel`, `BudgetsApi`, `isOldServer`, `budgetMonthKey`).

## Talks to
- Trace API: `GET /api/budgets?month=YYYY-MM` (budgets with `carried`, `limit` and `spent`), `POST /api/budgets` (the app makes the id; 201 new, 200 already there or restored), `PATCH` and `DELETE /api/budgets/{id}` (`apps/api/src/modules/budgets/`); `GET /api/categories` for the names (read in parallel with the list).
- Route: `/plan/budgets`, a child of the Plan branch on the root navigator; the Plan tab's Budgets tile and hero open it and the widget's budgets deep link (`app.dart`) pushes it; Plan keeps no second list.
- Realtime: `budgets` and `transactions` events invalidate `budgetsProvider` (`realtime_dispatcher.dart`).

## Rules and gotchas
- The month is an `AsyncView`: a reload keeps the budgets, a failed one adds the stale line; an older server still shows "Update the server" (the `error` builder); any other failure is `ErrorState` by cause with Retry.
- Amounts are paise. `amount` is what the person set; `carried` is last month's unspent amount when rollover is on; `limit` is the two added, and the bar and "left" use it. The server works `spent` out per category for the month.
- A budget belongs to a category id (an expense category) and a month (`YYYY-MM`). `Budget.category` is the name looked up from `/api/categories`, empty when unknown.
- Level: over when spent is above the limit, near at or above `alertPercent` (50 to 100), paused when not `active`. Every state has words as well as colour.
- One budget per category and month. The server answers 409 `CONFLICT` for a repeat; creating with the id of a deleted budget restores it.
- Trace has no idempotency keys: the sheet makes the new budget's id once, so a retry returns the same budget (`BudgetsApi.create(id:)`).
- A plain 404 (no `NOT_FOUND` envelope) still reads as "update the server" through `isOldServer`; Trace itself answers its own `NOT_FOUND` for a missing budget.
- The sheet's category cannot change when editing; delete the budget and add another.
- `Slab` does not stretch its content (loose stack): wrap rows that must span the card in `_fill`.
- The over-limit pulse starts when a tile first shows over, including a live update that pushes it over; only the first over tile buzzes (`Haptics.warn`). Skipped under "remove animations".
- Swiping uses its own controller so it can be grabbed mid-slide; the month changes in the provider only once the old month has slid out.
- Deleting a budget is undoable instead of confirmed: Undo creates it again with its own id (`BudgetsApi.restore`), which brings back its limit, alert level, rollover and paused state in one call. The Undo callback holds the API, the `ProviderContainer` and the messenger, not the sheet, because the sheet is gone by then.
- Picking a tile moves focus to the amount when it is empty. Tiles for categories that already have a budget are not shown, and there is no free text: a budget needs one of the person's existing expense categories.
- Budget totals on Overview come from `GET /api/overview` (`budgets`), not from this list.
- (Ticket 56) `budget_sheet.dart` saves and deletes through `SaveRunner` (`_write`): retries with the same id, "Weak connection, still saving…", every error caught; a create or edit offline can wait in the pending list; a repeated delete counts as done; an edit sends `X-Base-Updated-At` (`Budget.updatedAt`); a 409 without `current` (a budget that exists) keeps the server's own reason.

- "N% used" is `Budget.percentLabel` (`lib/core/percent.dart`): rounded down under the limit, up over it (100.2% is 101%), "<1%" for a first small spend; the ring clamps, the label does not.

- Above text scale 1.3 the scroll body keeps `AppSpace.xl` under it (not `m`) so the last row (Carry over, Active) clears the `ScrollFade` into the pinned button. Test: `2x: Carry over is reachable` in `test/budgets_test.dart`.


## Tests
- `test/budgets_test.dart` (levels, API calls and keys, old server, screen states at 1x and 2x text in both themes, swipe, buzz, pace, sheet validation and saving, colour contrast), `test/realtime_test.dart`, `test/plan_test.dart`.
- `docs/qa-matrix.md` rows 86 and 90.
- (Ticket 56) The sheet keeps an encrypted draft (`budget.new.<year>-<month>`, `budget.edit.<id>`) with "Restore unsaved entry?"; `reopenBudgetDraft` reopens a refused pending save in its month.

## Last changed
Automatic refresh: the budget sheet no longer calls `afterWrite` after a save or delete; the API client does (kept: conflict, failed Undo, pull to refresh).
HIG audit wave 1: the budget sheet's category picker cell and header tile use `CategoryTile(scales: false)` (fixed extent).
Spacing group 1 (S3): budget category tiles are the default 44 dp and round; the skeleton circle is `AppSizes.tile`.
Whole-rupee rule (`wholeOrSmall`): an over-limit under ₹0.50 reads "Over by ₹0.40", never ₹0; "left" and "over" are the shown limit minus the shown spent (`shownLeft`, ring hero and tiles).
Design audit K2: no red/amber corner washes and no glow on an over-limit tile (swell and buzz only); bucket header dots use `bucketColor(c, ...)`.
Design audit group 1: the warn-at ring and status icons scale with the text (`LiveRing`, `scaledIconSize`);
Percent labels (`lib/core/percent.dart`: floor under the limit, ceil over, "<1%");
Ticket 56 (saves that survive a weak connection: the shared `SaveRunner`, "Save when connection is back", base `updatedAt` on edits; ADR 0032);
States audit (`AsyncView` for the month, Retry);
Trace budgets (`/api/budgets`, category ids, restore by id); ticket 89 (Budgets redesign); ticket 92 (sheets redesign); ticket 39 (Budgets).
- No layout shift while loading: the list waits until the plan and the categories have settled (so it shows once, grouped or flat, never regrouped); a month swipe keeps the old month, dimmed (`AsyncView(keepPrevious: true)`, the old list keeps its own month); `_Loading` is the real hero and tile laid out invisibly (`SizedSkeleton`) with bars drawn over them. Tests: `test/no_shift_money_test.dart` (keys `budgetsHero`, `budgetsHeroGap`).
- Type: the hero figure is `MoneySize.display` (40; a page figure is never smaller than the 34 title), row amounts `MoneySize.row`, bucket "left" line w500. No hand-set sizes or w700.

Month stepper (audit L2): Plan's `PlanMonthBar` treatment, two `RoundIconButton`s with the label between (tooltips, liveRegion label kept; Budgets also steps into future months).

Sheets (spacing group 4): the budget sheet body starts at padding top 0 under the header's 16.

HIG audit wave 2 (H2, H14, H16, wave 1 leftovers): a budget that is fine is ink (`budgetColor` ok), never the income green; `BudgetRing` has no glow (flat like `ProgressRing`); the Not sorted caption counts budgets ("3 budgets") instead of repeating the hero; Wants group dot is `c.want`; the budget sheet disables "Add budget" until a category and a limit are set, with one reserved helper line above it (`budgetMissing`: "Choose a category to add it." / "Enter a limit to add it."); the "Warn me" `_Well` is a group on `SheetSurfaceScope`; Lucide icons replace Material `Icons.*`; the status glyph of a near budget is `amberText`.
Spacing re-audit (R3, R10, R25): 12 dp gap under the month bar in every branch (stale comment removed); bucket headers sit at the 16 edge with the dot after the name, 32 between sections (`BucketHeader(top:)`, 20 under the hero's 12 gap); ring label box is the ring's inner diameter minus 24 wide and 76 high; `_Well` is wrapped in `Card2GroupScope.wrap`.

Data freshness (D14): the budget sheet's save, delete and Undo are refreshed by the API client; a conflict, a failed Undo and pull to refresh call `afterWrite([Resource.budgets])`, so Plan and Home refresh with the list; the screen no longer invalidates after the sheet closes.
