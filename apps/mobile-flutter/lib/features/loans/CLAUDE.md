# Loans
Purpose: money lent and borrowed, with repayments: the net of both, a card per loan, add, edit, repay, history, mark settled, delete. Opened from Plan > Loans.

## Files
- loans_screen.dart: `LoansScreen` (`DetailScaffold`; hero, an All / Lent / Borrowed switch when both exist, open loans, then a Settled group; empty, error and "update the server" states; pull to refresh), `LoansHero` (net owed or owing as a counting figure over a two-segment split bar), `LoanCard` (a `Slab`: avatar, name, which way and when due, what is left, a `GlowBar` of what is repaid; stacks past 130% text), `LoansEmpty`, `LoansSkeleton`.
- loan_detail_sheet.dart: `showLoanDetail` / `LoanDetailSheet`: ring of what is repaid, what is left, facts as pills, the repayment history, Add repayment, Edit, Mark as settled or Reopen, Delete. Watches `loansProvider` so a payment shows at once.
- loan_sheets.dart: `LoanFormSheet` (new: Lent / Borrowed switch, name with a live avatar, big amount, date, due date, optional account, interest; edit: name, due date, interest, note, the amount is fixed) and `RepaymentSheet` (ring closing as you type on the keypad, "received or paid in full", date, optional account). Both end in a pinned `ProgressButton`.
- loan_style.dart: `loanColor` (green lent, amber borrowed), `directionLabel`, `dueLine`, `dueShort`.

## Talks to
- Providers: `loansProvider`, `loanRepaymentsProvider(id)`, `loansApiProvider` (`lib/core/loans.dart`); the client is `LoansApi` in `lib/core/api/loans_api.dart` on top of `ReviewApi.call`. Accounts for the optional account row come from `accountsProvider`; a write with an account refreshes accounts and Home.
- Web API: GET and POST `/api/integrations/loans`, GET PATCH DELETE `/api/integrations/loans/{id}`, GET and POST `/api/integrations/loans/{id}/repayments` (web `src/lib/loan-service.ts`).
- Realtime: `loans` and `repayments` refresh the list if it was opened (`lib/core/realtime/realtime_dispatcher.dart`).
- Route: `/plan/loans`, pushed on the root navigator from the Plan tab.

## Rules and gotchas
- Amounts are paise. `direction` is `given` (lent: they owe you) or `received` (borrowed: you owe). A loan marked settled owes nothing (`Loan.owed`) even if the server kept a remaining amount; "Mark as settled" only flips the flag and records no payment.
- The server cannot change the amount, direction or start date after creation, and cannot clear a due date. The edit sheet says so; a wrong amount means delete and add again.
- A loan created with an account books the principal as a transaction and moves that balance; a repayment with an account does the same (income for lent, expense for borrowed); deleting a loan reverses it. The create route has no description field, so the note is only editable after the loan exists.
- Repayments are capped at what is left in the sheet; the server also clamps at zero.
- Every write sends an idempotency key; the sheets keep one key per distinct save so a retry applies once.
- A 404 that is not `NOT_FOUND` means the server has no loans routes: show "update the server", never crash (`isOldServer`).
- Hide balance applies here (`balanceHiddenProvider`): dots, no count-up, "amount hidden" spoken.
- No looping animation on this screen (it would stop `pumpAndSettle`); the hero uses `Slab`, not `AuroraBackdrop`.

## Tests
- `test/loans_test.dart` (model and totals, API requests and keys, list, filter, ordering, hidden balances, empty, loading, old server and retry, realtime refresh, new and edit sheets, retry with the same key, repayment sheet, detail sheet actions, 1x and 2x text in both themes), `test/plan_test.dart` (Loans tile).
- `docs/qa-matrix.md` row 102.

## Last changed
PR for ticket 61 (the money sign in typed amounts and chart labels follows the base currency, `currencySymbol(baseCurrencyCode)`); Ticket 42 (Loans and repayments).
