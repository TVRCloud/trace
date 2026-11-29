# Activity
Purpose: the Transactions tab (`/activity`; search, filters, day totals) with add, edit and delete (with Undo) of transactions and transfers by hand, plus a Captures segment showing this phone's capture log.

## Files
- activity_screen.dart: the Transactions tab (large title, Alerts bell and profile avatar, no add button of its own: the shell's round New entry button adds). A "N payments to review" card on top when `homeProvider` has `toReview` (pushes `/review`); search (a mic in the field opens Munshi when the orb is on) with a round date button beside it (in the pill row at large text); All / Spent / Income / Moved segments; account and Category pills (the category is a Trace category looked up from `categoriesProvider`); a Captures pill where the phone can capture; day-grouped rows (grouped by the row's `localDate`); an empty state with a New entry button, or Clear filters when filters hide everything.
- filter_sheet.dart: date preset and category filter sheet (`showActivityFilterSheet`, `DatePreset`); the categories are the live ones from `categoriesProvider` (both kinds, an archived one stays while it is selected); `FilterSection` limits it to Dates (the round button) or Category (the pill). No tag filter: Trace has no tags.
- ledger_detail_sheet.dart: transaction detail (category name looked up from its id, payee, note, date, source) with Edit and Delete. Delete asks first, then soft-deletes; the toast has Undo, which calls `POST /transactions/{id}/restore`.
- add_transaction_sheet.dart: `AddTransactionSheet`, one sheet for new and edit. Titled New entry (Edit transaction with `edit:`). An `EntryPanel` on top (account and date chips, or the date alone for a transfer; the big figure; the optional note "What was it for?"), then Spent / Received / Moved, then the kind's part sliding in (a `CategoryGrid` of the Trace categories of that kind and an optional payee field; or From and To cards with a swap), keypad pinned under the thumb, a full-width primary button. An edit can change any field and sends only what changed. `addTransactionFlow({kind, fromAccountId})` (sheet then toast with Undo, which deletes the new row; used by the shell's New entry button, widgets, the empty Transactions state and an account's Transfer button), `showEditTransaction`, `refreshAfterLedgerWrite` and `refreshLedger` (the same for a container, for toasts that outlive the sheet).
- txn_sheet_parts.dart: pieces the sheet uses: `TypeSwitch`, `KindSwitch` (Spent, Received, Moved; `showLend` is off), `EntryPanel`, `SlideSwap`, `TransferEnds`, `AmountHero`, `CategoryGrid` (round tiles for `List<Category>`, no custom text), `InfoChip`, `SheetPrimaryButton` (the account sheet uses it too), `txnTint`.
- ledger_row.dart: one ledger row (`LedgerToken`, a round tinted category token; name, status, signed amount); a transfer shows "HDFC to Wallet" and an unsigned amount (`transferPath`). The name is the payee, else the note, else the category's name (`ledgerTitle`).

## Talks to
- Providers (`lib/core/providers.dart`, `prefs.dart`): `activityFeedProvider`, `activityTabProvider`, `accountsProvider`, `outboxLogProvider`, `outboxTickProvider`, `captureStatusProvider`, `searchHistoryProvider`; `categoriesProvider` (`lib/core/categories.dart`).
- API: `GET /api/transactions` (keyset: `limit`, `cursor`, `type`, `accountId`, `categoryId`, `q`, `from`, `to`), `POST /api/transactions` (id made by the app), `PATCH` and `DELETE /api/transactions/{id}`, `POST /api/transactions/{id}/restore`; all through `TransactionsApi` (`lib/core/api/transactions_api.dart`, `transactionsApiProvider`).

## Rules and gotchas
- Lists return `{items, nextCursor}`; `ActivityState.nextCursor` null is the last page (`hasMore`). There is no total.
- Creates carry a UUIDv7 `id` made by the app (`newUuidV7`); no Idempotency-Key. The id is kept across retries of the same values and renewed when a value changes (`_signature`).
- A transaction is expense, income or transfer. Amounts are positive paise; an expense or income needs a category, a transfer needs `toAccountId` and has no category (the API enforces it; the sheet only enables Save when it holds).
- Trace has no tags, splits, receipts, foreign currencies, "deductible" flag, original-message view or Lent: none of them are offered here. Lent belongs to Loans, which Trace does not have.
- `occurredAt` and `localDate` both come from the date the person picked (the phone's local day); the time of day of "now" is kept for a new row. The settings time zone is not applied on the phone.
- Moved (transfers) is not an `ActivityTab` value (that enum lives in `providers.dart` and Home's "See all" uses it): the screen keeps `_transfers` on top of the All tab and filters `type=transfer`; any change of `activityTabProvider` clears it.
- Review, Plan and Settings are pushed over the tabs: use `context.push('/review')`, never `go`.
- Nested `AnimatedSize` at zero duration (Remove animations) re-dirties itself during layout, so the panel and `SlideSwap` skip it under reduced motion.
- The kind colours the panel, figure and switch thumb: spent red, received green, moved graphite. The primary button is the theme's primary for every kind.
- A save shows a check for about half a second, then closes (no wait under Remove animations). Tests call `pump(1s)` after a save: `pumpAndSettle` alone ends before that timer.
- Writes need a connection (no offline queue). A failed save keeps the form filled and shows the reason above the button (`ApiException.plainMessage`).
- A filter change restarts the feed at page one and drops stale responses from the older filter (`ActivityFeed` in `providers.dart`). A quiet refresh re-reads as many rows as are shown (up to the API's limit of 100).
- `activityTabProvider` lives outside the screen so Home's "See all" can open a specific segment. Search history is stored in prefs and cleared on sign-out.
- Amounts use `AmountText` and `lib/core/money.dart` (integer paise, in the base currency from Trace settings); see `docs/design-system.md` for layout rules (200% text).
- On an expanded window (840 and up, not on the Captures segment) Activity is a `Row`: the ledger list, and a fixed details pane (`AppLayout.detailPane`, key `detailPane`) holding `LedgerDetailSheet` with `onClose` set. A tap sets `_selected`; narrower windows open the sheet (`showLedgerDetail`).

## Tests
- `test/manual_transaction_test.dart` (the API requests, add, edit, delete and Undo, transfers, errors, layout at 1x and 2x text), `test/activity_features_test.dart` (Transactions tab, filter sheet, dates, empty state), `test/ui_logic_test.dart` (cursor paging, day grouping), `test/wide_screens_test.dart`, `test/screens_test.dart`, `test/hardening_ui_test.dart`.
- `docs/qa-matrix.md` rows 262, 34, 35, 36, 66, 89, 90, 105, 124, 125 to 128.

## Last changed
Trace conversion (ADR 0016, issue 20): the real `/api/transactions` with keyset paging, Trace categories, Undo through restore; tags, splits, receipts, foreign currencies and Lent removed.
