# Core API client
Purpose: typed Dio client for the backend's integration API, with envelope unwrapping, error mapping and the (ignored) `Idempotency-Key` header.

## Files
- review_api.dart: `ReviewApi` (`sendBytes` posts raw bytes such as a receipt photo, `getBytes` reads an image; all REST calls and the SSE stream; `call` and `request` let a feature client in its own file reuse auth, envelope and idempotency; `request` takes an optional `receiveTimeout` and a body that is already JSON text, and an answer over 200,000 characters is decoded on another isolate), `AuthSource`, `FixedAuth` (key check on Connect). `resolveCapture` takes `categoryId` for an expense or income, or `type: 'transfer'` with `toAccountId` (a card bill) and no category; `InboxCapture.suggestedToAccountId` (`review_models.dart`) is optional.
- api_error.dart: `ApiException.notConnectedMessage` (the "Not connected" copy; the shared error widgets show nothing for it).
- api_error.dart: `ApiException` mapped from `{success:false, error:{code,message,retryAfterSeconds?,reason?,details?}}` (`details` is kept as a map: import answers `code`, `headers`, `missingColumns`; `errorCode` reads `details.errorCode`, RATE_UNAVAILABLE and RATE_OUT_OF_BAND on a foreign-currency write); `unwrapEnvelope`.
- notifications_api.dart: `NotificationsApi`, `AppNotification`, `NotificationsPage`, `NotificationKind` (inbox list, mark read, read-all) on top of `ReviewApi.call`.
- household_api.dart: `HouseholdApi` (`GET`/`POST /shares`, `PATCH`/`DELETE /shares/{id}`, `POST /shares/{id}/code|accept|decline`, `GET /shared/{ownerId}/accounts|transactions|budgets|summary`, `POST /shared/{ownerId}/transactions` for editors), `HouseholdShare`, `SharesResult`, `IssuedShare` (the code is only in the first answer, a replay has none), `SharedAccounts`, `SharedTransaction`, `SharedPage` (`{data, total}`), `SharedSummary`, `ShareRole`; amounts are minor units in the owner's currency; every write carries an Idempotency-Key (ignored by the API).
- goals_api.dart: `GoalsApi` and `SavingsGoal` (goals list, create, update, delete) on top of `ReviewApi.call`.
- tax_api.dart: `TaxApi` (`GET /api/integrations/tax?fy=`, the CSV from `/tax/export` through `ReviewApi.getText`, `PATCH /tax/settings` with `{add, remove}`, `PATCH /tax/transactions/:id` with `{deductible: true|false|null}`), `TaxSummary`, `TaxMonth`, `TaxCategoryTotal`, `TaxExportFile`, `fyLabel`, `taxUnsupported`, `taxErrorMessage` (fixed copy only). Amounts are minor units of the base currency.
- forecast_api.dart: `ForecastApi` (`GET /api/integrations/forecast?days=N`, read only), `ForecastData`, `ForecastPoint`, `ForecastEvent`, `ForecastKind`; no day list means an older server
- cash_api.dart: `CashApi` (summary, save on `/api/integrations/cash`), `CashSummary`, `CashAccount`, `CashWithdrawal`
- net_worth_api.dart: `NetWorthApi` (net worth by range, manual assets list, add, edit, archive on `/api/integrations/net-worth`), `NetWorth`, `NetWorthPoint`, `BreakdownRow`, `ManualAsset`, `AssetKind`, `NetWorthRange`
- loans_api.dart: `LoansApi` (list, create, update, delete, repayments, addRepayment on `/api/integrations/loans`), `Loan`, `LoanDirection` (`given` is lent, `received` is borrowed), `Repayment`, `RepaymentResult`; on top of `ReviewApi.call` like goals.
- data_api.dart: `DataApi` (export CSV via `ReviewApi.getText`, import preview and commit), `ImportMapping`, `ImportRequest`, `ImportPreview`, `ImportResult`, `ExportFile`, `DateOrder`, `AmountSign`, and the helpers `importCode`, `needsMapping`, `importUnsupported`, `dataErrorMessage`.
- aa_api.dart: `AaApi` (overview, createConsent, refresh, mapAccount, sync, revoke on `/api/integrations/aa`; every write takes its idempotency key), `AaOverview`, `AaConsent`, `LinkedAccount`, `ConsentStatus` (with `unknown` for a newer server's word), `AaLink` (the consent page address is returned once and has no `toString`), `AaSyncResult`, `AaRevokeResult`, `isAaNotConfigured` (503 `AA_NOT_CONFIGURED`); on top of `ReviewApi.call`.
- rules_api.dart: `RulesApi` (list, create, update with a map so `null` clears, delete, test on `/api/integrations/rules`), `CategoryRule` (with `matches`, the server's contains or equals), `RuleField`, `RuleOp`, `RuleTestResult`; on top of `ReviewApi.call` like loans.
- transactions_api.dart: `TransactionsApi` (`/api/transactions`: `list` with a keyset cursor and filters, `get`, `create` with an app-made id, `update` with only the changed fields, `delete` (soft), `restore` for Undo), `localDateOf`, `transactionsApiProvider`; built on `ReviewApi.request` (no Idempotency-Key: the id is the key).
- categories_api.dart: `CategoriesApi` (`/api/categories`: list with archived, create with an app-made id, update; no delete), `categoryIconKeys`. Provider and helpers in `lib/core/categories.dart`.
- settings_api.dart: `SettingsApi` (`/api/settings`: get, patch base currency, time zone, week start; a currency change after money exists answers 409), `currencyNames`. Provider in `lib/core/currencies.dart` (`settingsProvider` makes the app count in the base currency).
- weekly_review_api.dart: `WeeklyReviewApi` (`GET /api/insights/weekly?week=`), `WeeklyReview`, `WeeklyCategory`, `WeeklyPayment`, `WeeklyBudgetNear`. Provider `weeklyReviewProvider` in `lib/core/weekly_review.dart` (invalidated by realtime). `overview_api.dart` also parses `limits` (`SpendLimit`, `OverviewLimits`); `Settings` carries `dailyLimit` and `weeklyLimit`.
- plan_api.dart (ADR 0036): `PlanApi` (`GET /api/plan?month=`, `PUT /api/categories/buckets` with `items` and `addDefaults`), `MoneyPlan`, `PlanSummary` (the overview's `plan`, with `usesDailyLimit`), `PlanSplit`, `BucketFigures`, `PlanConfidence`, `PlanBill`, `PlanCardDue`, `Bucket`, `PlanBasis`; lenient parsing (a missing field reads as nothing). `Overview.plan`, `WeeklyReview.split` (`WeeklySplit`), `Settings.monthlyIncome` and `split` (`SplitPercent`), `Category.bucket`, `Account.countsAsSavings` carry the rest; `CategoriesApi.create(bucket:)`, `AccountsApi.create(countsAsSavings:)`.
- uuid.dart: `newUuidV7()` (the id every create carries so a retry cannot add twice), `uuidPattern`.
- idempotency.dart: `newIdempotencyKey()` (`mob-<hex>`), `idempotencyKeyPattern`. The API ignores the header.
- stats_api.dart: `StatsApi` (`GET /stats?month&year&months=`), `parseStats`, `MonthRef`, `MonthStats`, `DayTotal`; a stats answer without `daily` (or `history` when asked for) throws the old-server error. Built on `ReviewApi.getJson`.
- budgets_api.dart: `Budget` (Trace shape: `categoryId`, `amount`, `alertPercent`, `carried`, `limit`, `spent`, `active`; `category` is the looked-up name), `percent` and `percentLabel` from `lib/core/percent.dart` (floor under the limit, ceil over, "<1%"), `BudgetLevel`, `BudgetsApi` (`list` reads `/api/budgets` and `/api/categories`, `create` with an app-made id, `update`, `delete`, `restore`); `isOldServer`. Built on `ReviewApi.getJson` and `request`.
- envelopes_api.dart: `EnvelopesApi` (plan for a month, assign and remove, move, copy, settings), `EnvelopePlan`, `Envelope`, `SuggestedEnvelope`, `EnvelopeMove`, `monthKey`, `envelopeErrorMessage` (the `details.errorCode` words). Built on `getJson` and `mutateJson`; any 2xx answer to a write (`setEnabled` included) counts as applied, whatever its body.
- accounts_api.dart: `AccountsApi` (`/api/accounts`: list with archived, create with an app-made id, update, archive, restore, delete, reorder, `netWorth` deltas), `NetWorthDeltas`, `accountTypes`, `cardNetworks`, `cardToJson`, labels. Plain Dart; the model is `Account` in `models.dart`.
- recurring_api.dart: `RecurringApi` (`/api/recurring`: `list`, `create` with an app-made id, `update` with only the changed fields, `delete`, `post` the next occurrence, `skip`), `RecurringSeries`, `RecurringPost`, `RecurringGroups`, helpers `dueThisWeek`, `dueNowCount`, `soonestDue`, `scheduleLine`, `repeatLabel`, `shortDate`, `fieldIssues` (the 400 `issues` by field). Plain Dart. Provider `recurringProvider` in `lib/core/recurring.dart` (invalidated by realtime).
- subscriptions_api.dart: `SubscriptionsApi`, `Subscription`, `SubscriptionStatus` (list what the server detected with status all, confirm, dismiss or put back one with PATCH and an Idempotency-Key).
- holdings_api.dart: `HoldingsApi`, `Holding`, `HoldingKind`, `HoldingSip`, `HoldingFd`, `HoldingsResult`, `HoldingTotals`, `KindTotal`, `UpcomingSip`, `HoldingDetail`, `SipInput`, `FdInput` (list with totals, kinds and SIPs, detail with the last manual values, create, update (`null` clears note, units, SIP), set value by total or by price string, archive, SIPs; shared by `lib/features/investments/`).
- sinking_funds_api.dart: `SinkingFundsApi`, `SinkingFund`, `FundStatus`, `FundsResult`, `FundTotals`, `SavingsRate`, `SavingsMonth`, `SavingsAverage`, `SavingsTrend` (funds list with totals, create, update (`null` clears the monthly amount), delete, contribute with a signed amount, and the savings rate by month; shared by `lib/features/sinking_funds/`).
- anomalies_api.dart: `AnomaliesApi`, `Anomaly`, `AnomalyPage`, `AnomalyReply` (with the optional `tagged`), `AnomalySettings`, `muteName` (unusual-spending alerts; shared by `lib/features/anomalies/`).
- weekly_review_api.dart: `WeeklyReviewApi`, `WeeklyReview`, `WeekInfo`, `WeekTotals`, `WeeklySettings` (one week looked back on, and the weekly nudge settings; shared by `lib/features/weekly_review/`).
- bills_api.dart: `BillsApi`, `Bill`, `BillKind`, `BillStatus`, `BillSettings`, `BillsResult` (upcoming bills with reminder settings, mark one paid, save settings; shared by `lib/features/bills/`).
- refunds_api.dart: `RefundsApi` (list suggestions, confirm, reject on `/api/integrations/refunds`), `RefundSuggestion`, `RefundStatus`; built on `getJson` and `mutateJson`. `RefundOriginal` (the matching expense) is in `models.dart` because the review inbox item embeds it as `refundSuggestion`.
- backup_api.dart: `BackupApi` (`create` a backup from a passphrase, `restore` a picked file with `dryRun`), `BackupMade`, `RestoreReport`, `RestoreCount`, `BackupFile`, `parseBackupFile` and `parseBackupBytes` (size and format check of a picked file; the bytes version runs on another isolate and keeps only the text and made-at time), `backupErrorText` (fixed sentences by the server's code and `reason`, never its text), `backupKinds`, `BackupApi.wait` (65 s answer wait), `BaseCurrencyChange`. The passphrase is only ever in the request body of one call.
- models.dart: freezed models (`Account`, `CardDetails`, `Category`, `Settings`, `LedgerTransaction`, `TransactionPage`, `Capture`, `ReviewInbox`, `Summary`, ...). `models.freezed.dart` and `models.g.dart` are generated.

- (Ticket 56) `ReviewApi`: every write made inside a save is recorded by the zone's `WriteRecorder` (`lib/core/offline/`) and keeps one Idempotency-Key across tries (the API does not read it); `request(headers:)` adds request headers, `ReviewApi.baseHeader` / `baseHeaders(updatedAt)` give an edit's `X-Base-Updated-At`; `onAuthFailure` (a `ReauthHandler`) is asked on 401 and 403 `SESSION_NOT_FRESH` and the call is sent once more when it answers true. `connectTimeout`, `receiveTimeout` are constants.
- (Ticket 56) `ApiException`: `isTimeout`, `isSessionNotFresh`, `isConflict`, `current` (the row a 409 sends), `requestId` from `x-request-id` on every path (`requestIdOf`, `fromDio`, `fromEnvelope(requestId:)`, `unwrapEnvelope(requestId:)`); a Trace error's `details` keeps `issues`, `current` and any `details` object.
- (Ticket 56) `update` on `TransactionsApi`, `AccountsApi`, `CategoriesApi`, `BudgetsApi` and `RecurringApi` takes `baseUpdatedAt`; `Category`, `Budget` and `RecurringSeries` carry `updatedAt`; `RecurringSeries.blocked` and `blockedLine`; `TransactionsApi.delete` answers null for a repeated delete (204, no body).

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
- GET and POST `recurring`, PATCH and DELETE `recurring/{id}`, POST `recurring/{id}/post` and `recurring/{id}/skip` (`recurring_api.dart`; under `/api/`, not `/api/integrations/`).
- GET `subscriptions?status=all&includeLapsed=true` and PATCH `subscriptions/{id}` (`subscriptions_api.dart`).
- GET and POST `holdings`, GET PATCH DELETE `holdings/{id}`, POST `holdings/{id}/value`, GET `holdings/sips` (`holdings_api.dart`).
- GET and POST `sinking-funds`, GET, PATCH and DELETE `sinking-funds/{id}`, POST `sinking-funds/{id}/contribute`, GET `savings-rate?months=` (`sinking_funds_api.dart`).
- GET `anomalies?status&limit&skip`, PATCH `anomalies/{id}`, GET and PATCH `anomalies/settings` (`anomalies_api.dart`).
- GET `weekly-review?week=` and GET and PATCH `weekly-review/settings` (`weekly_review_api.dart`).
- GET `bills?days=`, POST `bills/{id}/pay`, GET and PATCH `bills/settings` (`bills_api.dart`).
- GET `stats` (`stats_api.dart`).
- GET and POST `goals`, PATCH and DELETE `goals/{id}` (`goals_api.dart`).
- `/api/accounts`, `/api/transactions`, `/api/categories`, `/api/settings` (see the files above).
- Uploads (`POST /api/integrations/captures`) are Kotlin, not this client.

## Rules and gotchas
- `ApiException.userMessage` falls back to the server's own message for a code the app does not know. A screen that checks its input before sending (the wealth screens) uses `plainMessage` instead: the known copy, else fixed plain words for validation, a conflict or anything unlisted, never a raw server string.
- New feature API files go beside `review_api.dart` and call `ReviewApi.write` / `asMap` (same credentials, envelope and error mapping), as `transactions_api.dart` does; wrap them in a class with its own provider so tests can fake it.
- Every mutation sends an Idempotency-Key (kept, harmless). The API does not read `Idempotency-Key`; the header is harmless and does nothing. A retry is safe only where the route makes it so: a client-made id (create), `alreadyApplied` (update with `X-Base-Updated-At`), a repeated delete is a success, and `X-Occurrence` (recurring post and skip).
- Credentials come per request from `AuthSource` (native encrypted storage); no key or Authorization value is stored or logged here.
- `validateStatus` accepts every status and the body is decoded by hand, so an HTML proxy error maps to a server error, not a parse failure.
- No redirects followed; 8 s connect and 15 s receive timeouts per try (ticket 56: `SaveRunner` retries, so one slow try must not take the whole wait); the event stream has no receive timeout.
- After editing `models.dart` run `dart run build_runner build --delete-conflicting-outputs`.
- Envelope and routes are defined in the web repo; see `docs/feature-map.md` for paths.

- `ReviewApi.request(..., receiveTimeout:)` lifts the default 15 s wait for a call the server may take longer over (import preview and Add).
- `ReviewApi.getText(path)` is for answers that are a plain file, not the JSON envelope (the CSV export); a failure still decodes the envelope. `ApiException.details` holds the envelope's `error.details` object when there is one (import answers `code`, `headers`, `missingColumns` there).

## Writes refresh by themselves
Every API write is mapped in write_resources.dart; the interceptor refreshes after it; a new write path fails test/write_resources_test.dart until mapped. A new endpoint call (`request`, `write`, `call`, `mutateJson`, `sendBytes`) needs its path in `lib/core/realtime/write_resources.dart`, with the `Resource` names it changes (an empty set if it changes nothing shown).

## Trends and the first payment
`Trends.recordedPeriods` (`trends_api.dart`) leaves out the periods that ended before `firstDate`, and `fullPeriods` (the months behind "usual") counts only those before the selected one, so nothing is compared with a month before the first payment.

## Tests
- `test/offline_saves_test.dart` (retries with the same id and key, base header, conflict, request id, re-auth retry).
- `test/household_test.dart` (sharing calls, models, error words), `test/budgets_test.dart` (budgets calls), `test/envelopes_test.dart` (envelope calls), `test/manual_transaction_test.dart` (TransactionsApi requests), `test/api_client_test.dart` (envelope, error mapping, Idempotency-Key on mutations, app update, goals api), `test/realtime_test.dart`.
- (Ticket 56) `ReviewApi.write` / `_mutate` take `headers`; `RecurringApi.skip(id, occurrence:)` sends `X-Occurrence`; `Settings.updatedAt` and `SettingsApi.update(baseUpdatedAt:)`. `AppRelease.sha256` null means the update is refused (no checksum file is published by `.github/workflows/android.yml`, GitHub's digest is the only source).

## Last changed
Automatic refresh: the client's interceptor asks the dispatcher to refresh after every 2xx write (`resourcesForWrite`); `test/write_resources_test.dart` scans these files for write paths.
Data freshness audit (D33): the docs and comments no longer claim the server dedupes on `Idempotency-Key`. `recurring_api.dart`: `post(id, occurrence:)` sends `X-Occurrence` like `skip`, so a repeated Add cannot add the next occurrence too.

Ticket 56 (per-try timeouts, recorded writes, base header, re-auth retry, request id everywhere, `updatedAt` and `blocked` on the models);
Ticket 66 (Account Aggregator calls); Ticket 65 (household sharing calls); Ticket 64 (holdings calls); Ticket 63 (tax calls; `LedgerTransaction.deductible`); Ticket 55 (sinking funds and savings rate calls); PR for ticket 38 (accounts calls); PR #28 (account models); PR #22 (changes and events calls).

HIG audit wave 3 (P7): `recurring_api.dart` `shortDate` goes through `shortDay` (core/dates.dart).

HIG audit wave 3 follow-up: `shortDay` takes `weekday` and `year`; `dayRangeText` puts the year on both ends when the ends differ in year or are outside the current year.
