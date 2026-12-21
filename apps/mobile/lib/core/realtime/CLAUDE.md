# Realtime refresh
Purpose: keep every screen that shows the same data in step after the app's own writes, a delivered capture and a resume. There is no live stream (the SSE client and its `/api/integrations/events` and `changes` calls were removed), so the app asks for the refresh itself.

## Files
- realtime_dispatcher.dart: `Resource` (names: `transactions`, `accounts`, `budgets`, `captures`, `categories`, `settings`, `recurring`, `notifications`, `plan`; `Resource.all` is all of them), `RealtimeDispatcher` (`realtimeDispatcherProvider`), `DataVersion` (`dataVersionProvider`).
  - `afterWrite(resources)`: for the app's own saves. Runs at once (no debounce), merges and cancels a waiting `request`, and completes when the refreshes it started have finished (Home, the Activity feed, categories, Review inbox when they are open). Never throws. This is the one call every save, delete, confirm and settings change makes (audit D3, D4, D11 to D14, D18).
  - `request(resources)` / `requestFull()`: debounced (600 ms trailing) for bursts: a delivered capture, `pending_writes` after a flush, and the resume in `app.dart`. `requestFull` is every `Resource` and also reads settings again (a change made on the web).
  - From a widget: `ref.read(realtimeDispatcherProvider).afterWrite(const [Resource.accounts])`. From code that outlives the widget (an Undo on a snackbar, Review after leaving): `container.read(realtimeDispatcherProvider).afterWrite(...)` with a `ProviderContainer` taken before the await.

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
- `pending_writes.dart` asks for a full refresh after a flush that sent something.

## Tests
- `test/realtime_test.dart` (dispatcher mapping, `afterWrite`), `test/data_freshness_test.dart` (generations, bell dot, midnight, stale Activity).

## Last changed
Data freshness audit (D3, D11 to D14, D18): `afterWrite`, the new resources, `dataVersionProvider`; rewritten (the old text described SSE, goals, loans and envelopes that no longer exist).
