# Core API client
Purpose: typed Dio client for the backend's integration API, with envelope unwrapping, error mapping and idempotency keys.

## Files
- review_api.dart: `ReviewApi` (`sendBytes` posts raw bytes such as a receipt photo, `getBytes` reads an image; all REST calls and the SSE stream; `call` and `request` let a feature client in its own file reuse auth, envelope and idempotency; `request` takes an optional `receiveTimeout` and a body that is already JSON text, and an answer over 200,000 characters is decoded on another isolate), `AuthSource`, `FixedAuth` (key check on Connect).
- api_error.dart: `ApiException.notConnectedMessage` (the "Not connected" copy; the shared error widgets show nothing for it).
- api_error.dart: `ApiException` mapped from `{success:false, error:{code,message,retryAfterSeconds?,reason?,details?}}` (`details` is kept as a map: import answers `code`, `headers`, `missingColumns`; `errorCode` reads `details.errorCode`, RATE_UNAVAILABLE and RATE_OUT_OF_BAND on a foreign-currency write); `unwrapEnvelope`.
- notifications_api.dart: `NotificationsApi`, `AppNotification`, `NotificationsPage`, `NotificationKind` (inbox list, mark read, read-all) on top of `ReviewApi.call`.
- credit_cards_api.dart: `CreditCardsApi`, `CreditSummary`, `CardSummary`, `CardStatements`, `Statement`, `OpenCycle` (read-only card dues and statements) on top of `ReviewApi.getJson`.
- household_api.dart: `HouseholdApi` (`GET`/`POST /shares`, `PATCH`/`DELETE /shares/{id}`, `POST /shares/{id}/code|accept|decline`, `GET /shared/{ownerId}/accounts|transactions|budgets|summary`, `POST /shared/{ownerId}/transactions` for editors), `HouseholdShare`, `SharesResult`, `IssuedShare` (the code is only in the first answer, a replay has none), `SharedAccounts`, `SharedTransaction`, `SharedPage` (`{data, total}`), `SharedSummary`, `ShareRole`; amounts are minor units in the owner's currency; every write carries an Idempotency-Key.
- goals_api.dart: `GoalsApi` and `SavingsGoal` (goals list, create, update, delete) on top of `ReviewApi.call`.
- tax_api.dart: `TaxApi` (`GET /api/integrations/tax?fy=`, the CSV from `/tax/export` through `ReviewApi.getText`, `PATCH /tax/settings` with `{add, remove}`, `PATCH /tax/transactions/:id` with `{deductible: true|false|null}`), `TaxSummary`, `TaxMonth`, `TaxCategoryTotal`, `TaxExportFile`, `fyLabel`, `taxUnsupported`, `taxErrorMessage` (fixed copy only). Amounts are minor units of the base currency.
- forecast_api.dart: `ForecastApi` (`GET /api/integrations/forecast?days=N`, read only), `ForecastData`, `ForecastPoint`, `ForecastEvent`, `ForecastKind`; no day list means an older server
- cash_api.dart: `CashApi` (summary, save on `/api/integrations/cash`), `CashSummary`, `CashAccount`, `CashWithdrawal`
- net_worth_api.dart: `NetWorthApi` (net worth by range, manual assets list, add, edit, archive on `/api/integrations/net-worth`), `NetWorth`, `NetWorthPoint`, `BreakdownRow`, `ManualAsset`, `AssetKind`, `NetWorthRange`
- loans_api.dart: `LoansApi` (list, create, update, delete, repayments, addRepayment on `/api/integrations/loans`), `Loan`, `LoanDirection` (`given` is lent, `received` is borrowed), `Repayment`, `RepaymentResult`; on top of `ReviewApi.call` like goals.
- data_api.dart: `DataApi` (export CSV via `ReviewApi.getText`, import preview and commit), `ImportMapping`, `ImportRequest`, `ImportPreview`, `ImportResult`, `ExportFile`, `DateOrder`, `AmountSign`, and the helpers `importCode`, `needsMapping`, `importUnsupported`, `dataErrorMessage`.
- aa_api.dart: `AaApi` (overview, createConsent, refresh, mapAccount, sync, revoke on `/api/integrations/aa`; every write takes its idempotency key), `AaOverview`, `AaConsent`, `LinkedAccount`, `ConsentStatus` (with `unknown` for a newer server's word), `AaLink` (the consent page address is returned once and has no `toString`), `AaSyncResult`, `AaRevokeResult`, `isAaNotConfigured` (503 `AA_NOT_CONFIGURED`); on top of `ReviewApi.call`.
- rules_api.dart: `RulesApi` (list, create, update with a map so `null` clears, delete, test on `/api/integrations/rules`), `CategoryRule` (with `matches`, the server's contains or equals), `RuleField`, `RuleOp`, `RuleTestResult`; on top of `ReviewApi.call` like loans.
- currencies_api.dart: `CurrenciesApi` (`GET` the table, `PATCH` the base on `/api/integrations/currencies`), `CurrencyTable` (base, `canChangeBase`, currencies with digits, rates as base units per one unit, `rateDate`, `stale`; empty rates are not an error), `CurrencyOption` (`supportedAsBase`: the server's flag, else true only for two-digit currencies). A 404 means an older server (`isOldServer`).
- transactions_api.dart: `TransactionsApi` (create, update, delete a transaction by hand; create also takes `tags` and `splits` (2 or more lines), update takes `tags`; create takes either `amount` or `originalAmount` + `originalCurrency` (+ optional `rate`), never both, never half) and `transactionsApiProvider`; built on `ReviewApi.write`.
- txn_extras_api.dart: `TxnExtrasApi` (tag list, a row's split lines read and replaced, receipt list, upload as the raw body, image bytes, delete), `SplitLine`, `SplitInfo`, `ReceiptMeta`, `txnExtrasApiProvider`. Receipts use `ReviewApi.sendBytes` and `getBytes`.
- transfers_api.dart: `TransfersApi` (create, update, delete a move between two own accounts on `/api/integrations/transfers`), `Transfer`, `transfersUnsupported` (old server: a 404 that is not the API's own NOT_FOUND, or a 405), `transferErrorMessage`; built on `ReviewApi.write`.
- idempotency.dart: `newIdempotencyKey()` (`mob-<hex>`), `idempotencyKeyPattern`.
- stats_api.dart: `StatsApi` (`GET /stats?month&year&months=`), `parseStats`, `MonthRef`, `MonthStats`, `DayTotal`; a stats answer without `daily` (or `history` when asked for) throws the old-server error. Built on `ReviewApi.getJson`.
- budgets_api.dart: `Budget`, `BudgetLevel`, `BudgetsApi` (list, create, update, delete); `isOldServer`. Built on `ReviewApi.getJson` and `mutateJson`, so a feature keeps its models out of `models.dart`.
- envelopes_api.dart: `EnvelopesApi` (plan for a month, assign and remove, move, copy, settings), `EnvelopePlan`, `Envelope`, `SuggestedEnvelope`, `EnvelopeMove`, `monthKey`, `envelopeErrorMessage` (the `details.errorCode` words). Built on `getJson` and `mutateJson`; any 2xx answer to a write (`setEnabled` included) counts as applied, whatever its body.
- accounts_api.dart: `AccountsApi` (list with archived, create, update, archive, restore on `/api/integrations/accounts`), `ManagedAccount`, `CardDetails`. Plain Dart, no generated code; new feature calls go in their own file like this and use `ReviewApi.request`.
- recurring_api.dart: `RecurringApi`, `RecurringSeries`, `Installment`, `RecurringDetail`, `InstallmentStatus` (list series, one series with every payment, mark a payment paid, skipped or upcoming, stop a series, make one through `POST transactions` with the recurrence fields). Built on `getJson`, `mutateJson` and `write`.
- rewards_api.dart: `RewardsApi`, `RewardRule`, `RewardKind`, `CategoryRate`, `CardRewards`, `RewardCycle`, `RewardsOverview` (a card's cashback or points rule and its estimate per cycle: read, replace with PUT, remove with DELETE, each write with an Idempotency-Key).
- subscriptions_api.dart: `SubscriptionsApi`, `Subscription`, `SubscriptionStatus` (list what the server detected with status all, confirm, dismiss or put back one with PATCH and an Idempotency-Key).
- holdings_api.dart: `HoldingsApi`, `Holding`, `HoldingKind`, `HoldingSip`, `HoldingFd`, `HoldingsResult`, `HoldingTotals`, `KindTotal`, `UpcomingSip`, `HoldingDetail`, `SipInput`, `FdInput` (list with totals, kinds and SIPs, detail with the last manual values, create, update (`null` clears note, units, SIP), set value by total or by price string, archive, SIPs; shared by `lib/features/investments/`).
- sinking_funds_api.dart: `SinkingFundsApi`, `SinkingFund`, `FundStatus`, `FundsResult`, `FundTotals`, `SavingsRate`, `SavingsMonth`, `SavingsAverage`, `SavingsTrend` (funds list with totals, create, update (`null` clears the monthly amount), delete, contribute with a signed amount, and the savings rate by month; shared by `lib/features/sinking_funds/`).
- anomalies_api.dart: `AnomaliesApi`, `Anomaly`, `AnomalyPage`, `AnomalyReply` (with the optional `tagged`), `AnomalySettings`, `muteName` (unusual-spending alerts; shared by `lib/features/anomalies/`).
- weekly_review_api.dart: `WeeklyReviewApi`, `WeeklyReview`, `WeekInfo`, `WeekTotals`, `WeeklySettings` (one week looked back on, and the weekly nudge settings; shared by `lib/features/weekly_review/`).
- bills_api.dart: `BillsApi`, `Bill`, `BillKind`, `BillStatus`, `BillSettings`, `BillsResult` (upcoming bills with reminder settings, mark one paid, save settings; shared by `lib/features/bills/`).
- refunds_api.dart: `RefundsApi` (list suggestions, confirm, reject on `/api/integrations/refunds`), `RefundSuggestion`, `RefundStatus`; built on `getJson` and `mutateJson`. `RefundOriginal` (the matching expense) is in `models.dart` because the review inbox item embeds it as `refundSuggestion`.
- backup_api.dart: `BackupApi` (`create` a backup from a passphrase, `restore` a picked file with `dryRun`), `BackupMade`, `RestoreReport`, `RestoreCount`, `BackupFile`, `parseBackupFile` and `parseBackupBytes` (size and format check of a picked file; the bytes version runs on another isolate and keeps only the text and made-at time), `backupErrorText` (fixed sentences by the server's code and `reason`, never its text), `backupKinds`, `BackupApi.wait` (65 s answer wait), `BaseCurrencyChange`. The passphrase is only ever in the request body of one call.
- models.dart: freezed models (`Capture`, `ReviewInbox`, `Account`, `LedgerTransaction`, `Summary`, ...). `models.freezed.dart` and `models.g.dart` are generated.

## Talks to
Web routes under `/api/integrations/`:
- GET `spend-limit`; PUT `spend-limit` (`ReviewApi.spendLimitJson`, `saveSpendLimit`).
- `GET` and `PUT envelopes?month=`, `POST envelopes/move`, `POST envelopes/copy`, `GET` and `PUT envelopes/settings` (`EnvelopesApi`).
- GET and POST `budgets`, PATCH and DELETE `budgets/{id}` (`BudgetsApi`).
- GET `summary`, `accounts`, `transactions`, `home`, `review`, `review/history`, `review/transactions/{id}`, `changes`, `events` (SSE), `app-update`, `app-update/download`.
- POST `transactions` (`transactions_api.dart`); PATCH and DELETE `transactions/{id}` (same file).
- POST `transfers`, PATCH and DELETE `transfers/{id}` (`transfers_api.dart`). `ReviewApi.transactions` adds `includeIncomingTransfers=true` whenever an account is filtered, so a list for an account also shows transfers into it (older servers ignore it).
- POST `review/transactions/{id}/confirm`, `review/transactions/{id}/corrections`, `review/captures/{id}/resolve`.
- DELETE `review/captures/{id}`.
- GET `notifications`, PATCH `notifications/{id}`, POST `notifications/read-all` (`notifications_api.dart`).
- GET `credit-cards/summary`, GET `credit-cards/{accountId}/statements` (`credit_cards_api.dart`).
- GET `credit-cards/rewards`, GET, PUT and DELETE `credit-cards/{accountId}/rewards` (`rewards_api.dart`).
- GET `transactions/recurring`, GET and DELETE `transactions/recurring/{id}`, PATCH `transactions/recurring/{id}/installments/{id}` (`recurring_api.dart`); a series is made with POST `transactions` plus `isRecurring` and the `recurrence*` fields.
- GET `subscriptions?status=all&includeLapsed=true` and PATCH `subscriptions/{id}` (`subscriptions_api.dart`).
- GET and POST `holdings`, GET PATCH DELETE `holdings/{id}`, POST `holdings/{id}/value`, GET `holdings/sips` (`holdings_api.dart`).
- GET and POST `sinking-funds`, GET, PATCH and DELETE `sinking-funds/{id}`, POST `sinking-funds/{id}/contribute`, GET `savings-rate?months=` (`sinking_funds_api.dart`).
- GET `anomalies?status&limit&skip`, PATCH `anomalies/{id}`, GET and PATCH `anomalies/settings` (`anomalies_api.dart`).
- GET `weekly-review?week=` and GET and PATCH `weekly-review/settings` (`weekly_review_api.dart`).
- GET `bills?days=`, POST `bills/{id}/pay`, GET and PATCH `bills/settings` (`bills_api.dart`).
- GET `stats` (`stats_api.dart`).
- GET and POST `goals`, PATCH and DELETE `goals/{id}` (`goals_api.dart`).
- POST, PATCH `{id}` and DELETE `{id}` on `accounts`, GET `accounts?includeArchived=1` (`accounts_api.dart`).
- Uploads (`POST /api/integrations/captures`) are Kotlin, not this client.

## Rules and gotchas
- `ApiException.userMessage` falls back to the server's own message for a code the app does not know. A screen that checks its input before sending (the wealth screens) uses `plainMessage` instead: the known copy, else fixed plain words for validation, a conflict or anything unlisted, never a raw server string.
- New feature API files go beside `review_api.dart` and call `ReviewApi.write` / `asMap` (same credentials, envelope and error mapping), as `transactions_api.dart` does; wrap them in a class with its own provider so tests can fake it.
- Every mutation sends an Idempotency-Key; callers pass one per user action so a retry is applied once.
- Credentials come per request from `AuthSource` (native encrypted storage); no key or Authorization value is stored or logged here.
- `validateStatus` accepts every status and the body is decoded by hand, so an HTML proxy error maps to a server error, not a parse failure.
- No redirects followed; 15 s connect and 30 s receive timeouts; the event stream has no receive timeout.
- After editing `models.dart` run `dart run build_runner build --delete-conflicting-outputs`.
- Envelope and routes are defined in the web repo; see `docs/feature-map.md` for paths.

- `ReviewApi.request(..., receiveTimeout:)` lifts the default 30 s wait for a call the server may take longer over (import preview and Add).
- `ReviewApi.getText(path)` is for answers that are a plain file, not the JSON envelope (the CSV export); a failure still decodes the envelope. `ApiException.details` holds the envelope's `error.details` object when there is one (import answers `code`, `headers`, `missingColumns` there).

## Tests
- `test/household_test.dart` (sharing calls, models, error words), `test/budgets_test.dart` (budgets calls), `test/envelopes_test.dart` (envelope calls), `test/manual_transaction_test.dart` (TransactionsApi requests), `test/api_client_test.dart` (envelope, error mapping, Idempotency-Key on mutations, app update, goals api), `test/realtime_test.dart`.

## Last changed
Ticket 66 (Account Aggregator calls); Ticket 65 (household sharing calls); Ticket 64 (holdings calls); Ticket 63 (tax calls; `LedgerTransaction.deductible`); Ticket 55 (sinking funds and savings rate calls); PR for ticket 38 (accounts calls); PR #28 (account models); PR #22 (changes and events calls).
