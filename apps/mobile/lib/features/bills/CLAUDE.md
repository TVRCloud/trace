# Bills
Purpose: what is coming due on the phone: recurring payments, card statements and loans you owe, with how many days are left, a way to mark one paid, and the reminder setting.

## Files
- bills_screen.dart: `BillsScreen` (Plan > Bills) on `DetailScaffold`: a hero `Slab` (total due in the next 14 days, counts up, red with the overdue count in words), a quiet reminders row, bills grouped Overdue, Today, This week, Later as `BillCard`s with a `DateChit` (due day over month, tinted by urgency), skeleton, empty, error and "update the server" states. The bell in the bar opens the reminder settings.
- bill_sheet.dart: `showBillSheet`, `BillSheet`: the amount, name and due line; a recurring bill is marked paid in one tap, a loan can name the account the money left from, a card statement shows how to pay it and opens Credit cards. Pinned `ProgressButton`. `billErrorText` turns the server's reason into words.
- bill_settings_sheet.dart: `showBillSettingsSheet`, `BillSettingsSheet`: switch and a 1 to 14 days stepper, with a sentence saying what will happen. Saves only what changed.
- bills_look.dart: pure helpers: `dueText`, `leadText`, `kindLabel`, `kindIcon`, `kindColor`, `bucketColor`, `fullDate`.
- Data: `lib/core/bills.dart` (`billsProvider`, `billsApiProvider`, `billBucket`, `BillTotals`, `refreshAfterBillWrite`) and `lib/core/api/bills_api.dart` (`Bill`, `BillKind`, `BillStatus`, `BillSettings`, `BillsResult`, `BillsApi`).

## Talks to
- Web API: `GET /api/integrations/bills?days=14` (bills, settings, days), `POST .../bills/{id}/pay` (optional `accountId`), `GET` and `PATCH .../bills/settings` (`src/app/api/integrations/bills/**`, `src/lib/bills.ts`, `src/lib/bill-settings.ts`). The id is `recurring:<installmentId>`, `loan:<loanId>` or `card:<accountId>:<date>`, so it is URL-encoded.
- Route: `/plan/bills`, a child of the Plan branch on the root navigator; the Plan entry and its live tile (total due, "n overdue") are in `lib/features/plan/plan_screen.dart`.
- Realtime: `transactions`, `loans`, `repayments`, `accounts` and `statements` events reload an open `billsProvider` (`realtime_dispatcher.dart`).
- Reminders arrive as ordinary alerts (types `emi_due`, `credit_due`, `loan_due`) in `lib/features/notifications/`.

## Rules and gotchas
- Amounts are paise. `daysUntil` comes from the server in the person's time zone; the phone does not recompute it.
- Card statements are never marked paid here (`canMarkPaid` false, the server answers `NOT_PAYABLE`). Loans are paid in full; part payments belong to Loans.
- Only a recurring payment can be put back (Undo calls the recurring installment route with `upcoming`); a loan repayment cannot, so it has no Undo.
- Reminders are off until the person turns them on. On Vercel the reminders need an external scheduler for `/api/cron/bill-reminders`; the app only shows the setting.
- Each pay and each settings save has its own Idempotency-Key, kept for a retry of the same tap.
- A plain 404 (no `NOT_FOUND` envelope) is an older server: say "Update the server", never crash (`isOldServer`).
- `Slab` does not stretch its content (loose stack): the hero wraps its column in a full-width `SizedBox`. The amount on a card is in a `ConstrainedBox`, not `Flexible`, so it stays on the right edge.

## Tests
- `test/bills_test.dart` (models, buckets and totals, look, realtime, API calls and keys, list states at 1x and 2x text in both themes, hidden dots, empty, loading, error, old server, animations removed, paying a recurring bill with Undo, a loan with an account, a card statement, an already-paid refusal, the settings sheet), `test/plan_test.dart`.
- `docs/qa-matrix.md` row 108.

## Last changed
Ticket 51 (Bill due reminders).
