# Realtime refresh
Purpose: keep every screen that shows the same data in step after the app's own writes, a delivered capture and a resume. There is no live stream (the SSE client and its `/api/integrations/events` and `changes` calls were removed), so the app asks for the refresh itself.

## Rule
Every API write is mapped in write_resources.dart; the interceptor refreshes after it; a new write path fails test/write_resources_test.dart until mapped. A save does not call `afterWrite` itself.

## Files
- write_batch.dart: `WriteBatch`, a zone value that collects what writes changed. `SaveRunner.run`, `PendingWrites.flush` and the Review send open one (`RealtimeDispatcher.batch`); while it is open the interceptor only adds to it (the API client copies it into each request's `extra`), and when the outermost scope ends one `afterWrite(union)` runs. A write that ends as done through an error answer (a repeated delete that says not found, a repeated edit that says 409 with the values it sent) adds its resources by hand. A scope that has ended is not open any more (`isOpen`), so a later timer opens its own, and a late 2xx whose batch already closed makes the interceptor call `afterWrite` itself instead of adding to a dead batch.
- write_resources.dart: `resourcesForWrite(method, path)`: the one table from an API write (`POST /api/transactions/{id}/restore`, `PUT /api/accounts/order`, ...) to the `Resource` names it changes. An empty set is a write that changes no shown data (auth, push endpoints, notification preferences, and notification read, read-all and delete, which the notifier applies to its own list and the bell dot at once), written down on purpose. A path not in the table answers `{unmappedWrite}`: `afterWrite` then refreshes everything and the enforcement test fails until the path is added.
- realtime_dispatcher.dart: `Resource` (names: `transactions`, `accounts`, `budgets`, `captures`, `categories`, `settings`, `recurring`, `notifications`, `plan`; `Resource.all` is all of them), `RealtimeDispatcher` (`realtimeDispatcherProvider`), `DataVersion` (`dataVersionProvider`).
  - `afterWrite(resources)`: for the app's own saves. Runs at once (no debounce), merges and cancels a waiting `request`, and completes when the refreshes it started have finished (Home, the Activity feed, categories, Review inbox when they are open). Never throws. Every round refreshes Home when it is open: it carries the overview, the bell dot, the accounts and the names, which every resource touches. The `reviewApiProvider` interceptor calls it after every successful non-GET with `resourcesForWrite(...)`, so saves, deletes, confirms and settings changes need no call of their own (audit D3, D4, D11 to D14, D18). Calls in the same turn, or while a round runs, are joined by a microtask merge (no timer): a write outside a scope refreshes at once, writes inside a scope (a save, a flush, a Review send) refresh once at its end, and a write that lands during a round gets exactly one more round. `markStale` (default true) is for a person's own foreground save; a flush passes false. `settled()` completes when the round a write started has finished, for a row that stays busy until the list is new.
  - `request(resources)` / `requestFull()`: debounced (600 ms trailing) for bursts: a delivered capture and the resume in `app.dart`. `requestFull` is every `Resource` and also reads settings again (a change made on the web).
  - Manual `afterWrite` stays only where no write went through: pull to refresh and Retry, a failed or conflicting save that may have landed unseen (reload the latest), and Review's pending notifier after a failed send (an Undo is a write, so the client refreshes it) (rows hidden until the inbox stops listing them; a good send waits on `settled()`). From a widget: `ref.read(realtimeDispatcherProvider).afterWrite(...)`; from code that outlives the widget, `container.read(...)` with a `ProviderContainer` taken before the await.

## What each resource refreshes
- `transactions` and `captures`: Review inbox and counts, accounts (the shared loader is cleared first), managed accounts, credit summary, accounts trend, budgets, plan, weekly recap, recurring, Home, the Activity feed (quiet), Trends.
- `accounts`: the accounts set, plan, Home, credit summary, accounts trend, Trends.
- `budgets`: budgets, plan, Home.
- `categories`: `categoriesProvider`, budgets, plan, weekly recap, recurring, Home, the Activity feed (names), Trends.
- `settings`: budgets, plan, weekly recap, Home, Trends (time zone, week start, limits). `settingsProvider` itself is not read again after the app's own save (the controller already holds the answer); a full refresh reads it.
- `recurring`: recurring, plan, Home. `plan`: plan, Home. `notifications`: the inbox list (the bell dot comes with Home's overview).
- Trends lives in a feature (core may not import features), so it watches `dataVersionProvider`, which every round that moved money, names or the time zone bumps.

## Rules and gotchas
- Foreground only: nothing runs in the background. Refreshes keep old data on screen; do not add loading flags.
- A provider nobody has opened is invalidated or skipped (`.exists`), never created just to refresh it.
- Home's fetch is generation-checked (`core/home.dart`): a refresh asked after one started runs one more fetch, so it never gets an answer older than the write. `AccountsLoader.clear()` bumps a generation for the same reason.
- A quiet Activity refresh after a write retries once and then sets the feed's error (rows stay, Retry shows) instead of failing silently.
- `pending_writes.dart` sends through the same client inside one batch: the whole flush refreshes once, quietly (no `markStale`); it asks for nothing itself.

## Tests
- `test/write_resources_test.dart` (the table, the scan that fails on an unmapped write path, the interceptor, coalescing), `test/realtime_test.dart` (dispatcher mapping, `afterWrite`), `test/data_freshness_test.dart` (generations, bell dot, midnight, stale Activity).

## Last changed
Data freshness audit (D3, D11 to D14, D18): `afterWrite`, the new resources, `dataVersionProvider`; rewritten (the old text described SSE, goals, loans and envelopes that no longer exist).
Automatic refresh: `write_resources.dart` and the interceptor replace the hand-made `afterWrite` calls after saves; `afterWrite` coalesces; `settled()`.
