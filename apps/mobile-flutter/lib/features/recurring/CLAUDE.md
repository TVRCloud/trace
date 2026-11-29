# Recurring
Purpose: salary, rent, EMIs and subscriptions on the phone: what leaves the account by month end, a timeline of what is due, one series with every payment, marking a payment paid or skipped, stopping a series, and adding one.

## Files
- recurring_screen.dart: `RecurringScreen` (Plan > Recurring) on `DetailScaffold`: a hero `Slab` (money going out by month end, counts up, red with the overdue count in words), series grouped Overdue, This week, Later on a timeline rail (a hairline and a dot in the urgency colour; an overdue dot sends out one ring when it first shows), an Ended group, skeleton, empty, error and "update the server" states. `SeriesCard` puts the amount and how often on the right (under the name at big text).
- recurring_detail_screen.dart: `RecurringDetailScreen(id)` (`/plan/recurring/:id`): hero with the amount, how often, when the next one is due, a `GlowBar` of paid payments; "Coming up" and "History" lists (state as a word and an icon); tap a payment for Mark as paid, Skip this one or Put back to upcoming (an Undo snackbar puts the change back); "Stop this payment" asks first (`confirmDestructive`, it cannot be undone).
- recurring_sheet.dart: `showRecurringSheet`, `RecurringSheet`: amount as a big figure, money out or in, name, category tiles or typed, how often with an interval stepper, start date, optional number of payments, account. Pinned `ProgressButton`.
- recurring_look.dart: pure helpers: `bucketOf`, `dueText`, `cadenceText`, `RecurringTotals`, `installmentDate`.
- Data: `lib/core/recurring.dart` (`recurringListProvider`, `recurringDetailProvider`, `recurringApiProvider`, `refreshAfterRecurringWrite`) and `lib/core/api/recurring_api.dart` (`RecurringSeries`, `Installment`, `RecurringDetail`, `InstallmentStatus`, `RecurringApi`).

## Talks to
- Web API: `GET /api/integrations/transactions/recurring` (one row per series), `GET` and `DELETE .../recurring/{id}`, `PATCH .../recurring/{id}/installments/{id}`, and `POST /api/integrations/transactions` with the recurrence fields to make one (`src/app/api/integrations/transactions/recurring/**`, `src/lib/recurring-series.ts`, `src/lib/transaction-service.ts`).
- Route: `/plan/recurring` and `/plan/recurring/:id`, children of the Plan branch on the root navigator; the Plan row's `route` is set in `lib/features/plan/plan_screen.dart`.
- Realtime: a `transactions` event reloads an open `recurringListProvider` and the detail family (`realtime_dispatcher.dart`).

## Rules and gotchas
- Amounts are paise. A series is rows on the transactions collection grouped by `recurringId`; the list row carries `nextDue` (earliest unpaid payment), the detail carries every payment.
- The server has no edit and no pause for a series. To change one, stop it and add another; "stop" removes the unpaid payments and keeps the paid ones.
- Paying a payment moves the account balance on the server, putting it back reverses that. After any write `refreshAfterRecurringWrite` reloads recurring, accounts, budgets and Home.
- Cancelling a series cannot be undone (the unpaid payments are soft-deleted and the series stops being topped up), so it is confirmed. Marking paid or skipped is undoable instead.
- Each action has its own Idempotency-Key. Making a series: a retry of the same form reuses the key, a changed form gets a new one.
- A new series is not put in the review inbox (the server only marks plain one-off integration writes as unreviewed).
- "Overdue" is worked out on the phone from the date (the list row has no status); open-ended series show a rolling window of payments, so "x of y paid" counts that window.
- A plain 404 (no `NOT_FOUND` envelope) is an older server: say "Update the server", never crash (`isOldServer` from `budgets_api.dart`). A `NOT_FOUND` on the detail means the series is gone.
- Timeline rows are `IntrinsicHeight` rows; keep the cards on the rail short.
- `Slab` does not stretch its content (loose stack): the hero wraps its column in a full-width `SizedBox`.

## Tests
- `test/recurring_test.dart` (models, grouping, due text and totals, API calls and keys, realtime, list and detail states at 1x and 2x text in both themes, marking paid and Undo, skipping, putting back, stopping, the new payment sheet, old server, animations removed), `test/plan_test.dart`.
- `docs/qa-matrix.md` row 103.

## Last changed
Ticket 44 (Recurring payments).
