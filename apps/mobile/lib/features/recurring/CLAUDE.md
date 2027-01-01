# Recurring (Bills and recurring)
Purpose: a pushed page (`/plan/recurring`, titled Bills; from the Plan tile and Home's "Due this week" See all): every bill, subscription, salary or transfer that repeats (issue #41, ADR 0029). Groups Due now (Add and Skip), Coming up, Paused, Ended; a + in the top bar adds one; opening a row edits it.

## Files
- recurring_screen.dart: `RecurringScreen` (`DetailScaffold`): the four groups as `GroupedSection`s of `RecurringRow`, skeleton while loading, an empty card with "Add one", an error with Try again. Pull to refresh reloads. Hide balance masks amounts.
- recurring_row.dart: `RecurringRow` (category token or a swap icon for a move, name, "Every month · next 1 Jan", "Adds itself" or "Waits for you", amount; Add and Skip under a due row; `compact` drops the mode line for Home), `seriesName` (payee, else note, else category name, else "Transfer"), `autoPostLabel`.
- recurring_sheet.dart: `showRecurringSheet`, `RecurringSheet` (new and edit): Spent / Received / Moved (`KindSwitch`), the amount (`HeroAmountField`), account and To account rows (`showAccountPicker`), the category grid (`CategoryGrid`) for spent and received, payee, "Repeats every N" with day / week / month / year pills, Starts and Ends date rows (`pickRecurringDate`; Ends can be cleared), the "Add it by itself when due" switch (default off) and, when editing, Pause or Resume and Delete (asks first, no undo).
- recurring_sheet_actions.dart, recurring_sheet_pickers.dart: `part` files of `recurring_sheet.dart` (save, pause, delete and error mapping; the account, date and kind pickers). `recurring_date_picker.dart`: `DatePicked`, `pickRecurringDate`.
- recurring_actions.dart: `addSeriesNow` (post the next occurrence, then refresh accounts, Home, Activity and the list) and `skipSeriesOnce` (a plain snackbar, no Undo: a skip leaves no record). Shared with Home's card.

## With no account
The sheet says "Add an account first." (Moved with one account: "Moving money needs two accounts. Add another first.") with an "Add an account" button (`NeedsAccount`) that opens `showAccountSheet` over it; after a save the new account is picked (`placeNewAccount`) and everything typed stays. Said only once the accounts have loaded. Test: `test/add_account_first_test.dart`.

## Talks to
- `recurringProvider` and `recurringApiProvider` (`lib/core/recurring.dart`); `lib/core/api/recurring_api.dart` (`RecurringSeries`, `RecurringApi`, `RecurringGroups`, `dueThisWeek`, `dueNowCount`, `soonestDue`, `scheduleLine`, `fieldIssues`).
- API: `GET` and `POST /api/recurring` (the app makes the id), `PATCH` and `DELETE /api/recurring/{id}`, `POST /api/recurring/{id}/post`, `POST /api/recurring/{id}/skip` (`apps/api/src/modules/recurring/`).
- `categoriesProvider`, `accountsProvider`, `balanceHiddenProvider`. Reuses `KindSwitch` and `CategoryGrid` from `features/activity/txn_sheet_parts.dart`, `LedgerToken` from `ledger_row.dart`.
- Realtime: `transactions` events invalidate `recurringProvider` (`realtime_dispatcher.dart`).

## Rules and gotchas
- The list is an `AsyncView`: a reload keeps the bills (a failed one adds the stale line), the skeleton is one "Loading bills" region, a first failure is `ErrorState` by cause with Retry.
- Amounts are paise. "Today" is the phone's local day (`localDateOf`); the server judges "due" in the person's time zone, so around midnight the two can differ by a day until the next refresh.
- Due means `nextDue <= today` and not paused; ended means `nextDue` is null (ended wins over paused). A series that adds itself (`autoPost`) is still listed as due until the cron posts it.
- An edit sends only the changed fields; a schedule change restarts the series from the next date on or after today (server rule). Nothing changed closes the sheet without a request.
- The sheet checks what the web checks (amount above 0, category for spent and received, a different To account for a move, every 1 to 365, end not before start); server `issues` (`{path, message}`) show under their field by name.
- Add posts an occurrence that may already exist: the server answers `transaction: null` and the snackbar says it was already added.
- Delete is soft on the server and not undoable here (the confirm says so). What a series already added stays.
- The new series' id is made once per sheet so a retry cannot add two.
- (Ticket 56) `recurring_sheet.dart` saves, pauses and deletes through `SaveRunner` (`_write`); a create or edit offline can wait in the pending list; an edit sends `X-Base-Updated-At` (`RecurringSeries.updatedAt`). `recurring_actions.dart`: Add now is retried (the server adds an occurrence once); Skip is never retried on its own (each landed skip moves the series on) but every error ends in a snackbar. A row whose series stopped adding itself (`RecurringSeries.blocked`: account, category or failed) shows `blockedLine` in the expense colour (key `blocked-<id>`) and TalkBack reads it.
- No layout shift while loading (`docs/guidelines/states.md` section 2): the skeleton is a `SkeletonSectionHeader` and a grouped card of `SkeletonBillRow`s (in `recurring_row.dart`: token, name, schedule and mode lines counted from sample text at the real column width, amount, and with `actions: true` the Add and Skip bar), so a loaded list lands where it was. The category grid in the sheet is `RecurringCategoryGridSkeleton` (the grid's own columns and 52 dp tiles, two rows) instead of a fixed 120 px box. `Key('billsEnd')` closes the list for the no-shift test.

- Above text scale 1.3 the repeat unit (Day, Week, Month, Year) is a `DropdownButtonFormField` (key `recurringUnit`, no visible label since the "Repeats every" row names it; TalkBack hears "Repeat unit") instead of `SegmentedPills`, whose large-text layout is a clipped vertical stack; at 1x the pills stay. The scroll body keeps `AppSpace.xl` under it so the last row clears the fade into the pinned button. Tests: `2x:` and `1x:` in the `sheet` group of `test/recurring_test.dart`.


## Tests
- `test/recurring_test.dart` (model, grouping and due logic, API calls, provider refresh, screen states at 1x and 2x text in both themes, Add and Skip, hidden amounts, Home card, sheet validation and saving), `test/plan_test.dart` (the Plan tile).
- `docs/qa-matrix.md` row 275.
- (Ticket 56) `recurring_sheet_draft.dart`: encrypted draft and "Restore unsaved entry?", `reopenRecurringDraft` for "tap to fix". Skip now goes through `saveRunnerProvider` (retried) and sends `X-Occurrence: <due date>` on every try; a 409 says "This one already moved on. Showing the latest." Add also sends `X-Occurrence` (the API ignores the Idempotency-Key header). The API client refreshes every screen a new transaction changes; after a failed write `afterWrite([Resource.recurring])`; the row stays busy until the list lands.
- `test/no_shift_lists_test.dart` (bill rows and the category grid skeleton match the real ones; the list lands without a shift at 1x and 2x text).

## Last changed
Automatic refresh: after a write that went through, `_reloadList` waits on `settled()` (the API client already refreshed); after a failed write it asks for `recurring` itself.
Data freshness D2: Add sends `X-Occurrence` (the row's `nextDue`) so a repeat or retry cannot add the next occurrence; Add and Skip stay busy until the reloaded list lands (`_reloadList`).
HIG audit wave 1: save parses the amount once after validation (no `!`); a transfer row's amount is unsigned ink.
Spacing group 1 (S1): first Bills section header and its skeleton pass `top: AppSpace.gutter` (16 under the page title).
Design audit T7: row title is `rowTitleStyle` (16 sp), amount `MoneySize.row` 16.
Design audit P4: the kind switch is neutral (`KindSwitch(neutral: true)`).
Ticket 56 (saves that survive a weak connection: the shared `SaveRunner`, "Save when connection is back", base `updatedAt` on edits; ADR 0032); `blocked` on the row
States audit (`AsyncView`, skeleton region, Retry).
- Type: row amounts `MoneySize.row` (also the hidden mask and the skeleton).

Group 5 (large text): `RecurringRow` puts the amount on the name's line up to 1.3x text and under the name past it, never scaled down (one size per list, through `TrailingShareRow` at 40% of the row; a wider amount drops under the name); the schedule and mode lines run the full text width. `SkeletonBillRow` mirrors both layouts.

Sheets (spacing group 4): the sheet body starts at padding top 0 under the header's 16.

HIG audit wave 2 (H8, H16): the sheets are "New bill" / "Edit bill" (page is Bills); "Add" / "Save" is disabled until amount, account and category (or To account for a move) are set, with one reserved helper line above it (`recurringMissing`); the finer checks (repeat 1 to 365, end date, a different To account) still show under their field on tap. Lucide icons replace Material `Icons.*`.

HIG audit wave 3 (H8, H12, H19, P7, W1): Dates in rows and the sheet use `shortDay` ("1 Jan", year only when not this year).

HIG audit wave 3 follow-up: a move reads "Moved" (row title, TalkBack, series name); dates pass the settings-zone today into `shortDay`; the unit dropdown draws a Lucide chevron.
Spacing re-audit (R11, R28, R18): first Bills header and skeleton pass `top: 0` (page leaves 16); 12 dp between the Repeats-every box and the period switch; the period switch is `SegmentedPills(form: true)`.
