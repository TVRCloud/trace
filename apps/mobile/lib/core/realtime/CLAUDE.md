# Realtime sync
Purpose: keep Home, Activity, the review inbox and accounts current while the app is open, via SSE with a polling fallback.

## Files
- realtime_service.dart: `RealtimeService` (connect, reconnect with backoff, fall back to polling; `restart()` drops the open stream and connects again with the current key, used when a different key is stored), `RealtimeStatus`, `RealtimeTimings`, transport seam.
- realtime_dispatcher.dart: `RealtimeDispatcher`; maps resources to provider refreshes (transactions, accounts, captures, goals, notifications (the Alerts bell's unread count, alive app-wide while signed in), statements, loans, repayments, cash on transactions and accounts, the forecast on transactions, accounts, loans, repayments, statements and subscriptions, the open envelope month on `envelopes` and `transactions`, net worth on transactions, accounts, loans, repayments, `holdings` and `netWorth`, and the investments list on `holdings`), 600 ms trailing debounce; `Resource` names. The tax year (`taxSummaryProvider`) reloads on `transactions` only while the Tax screen is open (the gate is `taxYearProvider` existing, since a family has no single `exists`); the Plan tile's copy is not reloaded by events.
- `anomalies` (a `Resource` name) reloads `anomaliesProvider` and `anomalyOpenCountProvider` while either is alive (`lib/core/anomalies.dart`).
- sse.dart: `SseParser` and the event types `RealtimeReady`, `RealtimeDataChanged`, `RealtimePing`.

## Talks to
- Web API: `GET /api/integrations/events` (SSE), `GET /api/integrations/changes?since=` (via `ReviewApi`).
- Providers: `sessionProvider`, `realtimeStatusProvider`, `homeProvider`, `activityFeedProvider`, `reviewInboxProvider`, `accountsProvider`, `managedAccountsProvider` (the Accounts manager; `lib/core/accounts.dart`), `budgetsProvider`, `envelopesProvider` (only the month the Envelopes screen has open), `analyticsProvider`, `weeklyReviewProvider` (every opened week reloads on a `transactions` event) and `merchantsProvider` (on any `transactions` event; `lib/core/analytics.dart`), `goalsProvider` and `loansProvider` (only when those lists were opened), `creditSummaryProvider` (only when the cards screen was opened; `lib/core/credit_cards.dart`, worked out from the card accounts), `recurringListProvider` and `recurringDetailProvider` (only when the recurring screen was opened; a series is rows on the transactions collection), `refundSuggestionsProvider` (only when the refunds list was opened; a match is a field on a transaction).
- `main()` also asks the dispatcher to refresh after a native outbox change (1 s debounce).

## Rules and gotchas
- Foreground only: stops on pause, hidden, sign-out and a 401; no background connection, timer or poll.
- Every `ready` triggers a full refresh and a `changes` call for what moved while disconnected.
- After 3 failed connections, or no `ready` within 10 s, it polls every 25 s and retries SSE about every 2 minutes.
- Refreshes keep old data on screen; do not add loading flags.
- Flow, timings and resource table: `docs/realtime.md`.

- (Ticket 64) `holdingsProvider` and `holdingDetailProvider` reload on `holdings` only while the Investments screen has them open.
- (Ticket 56, audit H4) An `accounts` refresh clears the shared accounts fetch (`accountsLoaderProvider`) and invalidates `accountsProvider` and `managedAccountsProvider` too. The pending list asks for a full refresh after it sends.

## Tests
- `test/realtime_test.dart` (SSE parser, dispatcher, service).

## Last changed
Ticket 56 (managed accounts on `accounts`);
Ticket 154 (the notifications inbox is kept alive for the Alerts bell while signed in); Ticket 68 (the `envelopes` resource reloads the open envelope month); Ticket 66 (the `aa` resource reloads an open `bankSyncProvider`); PR for the Disconnect clean-up (`restart()`); Ticket 63 (the tax year reloads on `transactions`); Ticket 55 (sinking funds and the savings rate: the `sinkingFunds` resource reloads an open `sinkingFundsProvider`, and spending reloads an open `savingsRateProvider`); Ticket 57 (the weekly review reloads on transactions); Ticket 50 (subscriptions: the `subscriptions` resource reloads an open `subscriptionsProvider`); Ticket 51 (bills reload on transactions, loans, repayments, accounts, statements); Ticket 44 (recurring payments); PR #22 (live sync).
