# Realtime sync

The app keeps Home, Activity, the review inbox and accounts in step with the
server while it is open. Code: `lib/core/realtime/`.

## Flow

- `RealtimeService` runs only while signed in (`sessionProvider`) and the app
  is in the foreground (resumed). It stops on pause/hidden, sign-out and a
  rejected key (401), and restarts on resume or sign-in.
- `GET /api/integrations/events` is a Server-Sent Events stream (Bearer key,
  same auth and base URL as every other call, via `ReviewApi.eventStream`).
  Events: `ready {now}`, `data-changed {resource}`, `ping {}` (~20s).
  Resources: transactions, accounts, budgets, envelopes, goals, loans, statements,
  notifications, captures, anomalies, holdings, aa.
- The server closes the stream about every minute. The client reconnects at
  once after a stream that reached `ready`; failures back off 1s, 2s, 4s ...
  capped at 30s.
- On every `ready` the app does a full refresh and asks
  `GET /api/integrations/changes?since=<last now>` what moved while it was
  disconnected (`{now, changed: [...]}`; without `since` it answers an empty
  list plus the clock).
- Fallback: after 3 failed connections in a row, or a stream that never sends
  `ready` within 10s, the service polls `/changes` every 25s and retries SSE
  every ~2 minutes.
- `realtimeStatusProvider` is `live`, `polling` or `offline` (no UI yet).

## Refreshing

`RealtimeDispatcher` maps resources to refreshes and coalesces bursts (600ms
trailing debounce):

| resource | refreshes |
| --- | --- |
| transactions | Home, Activity (if opened), review inbox, accounts |
| accounts | Home, accounts |
| captures | Home, review inbox |
| budgets | Budgets screen (also refreshed by transactions, since spend moved) |
| envelopes | the open month of Plan > Envelopes (`envelopesProvider`; also refreshed by transactions, since spend moved) |
| goals | the Goals list, if it was opened (`goalsProvider`) |
| transactions (tax) | the Tax year screen, while it is open (`taxSummaryProvider`; the Plan tile's copy is refreshed by opening the screen or pulling to refresh, and what counts as deductible changes through the app itself, there is no event for it) |
| statements | the Credit cards screens, if opened (also refreshed by transactions and accounts, since dues moved) |
| anomalies | the Unusual spending inbox and the Plan tile's count, while either is open (`anomaliesProvider.refresh()`, `anomalyOpenCountProvider`) |
| holdings | the Investments screen and an opened holding, if open (`holdingsProvider`, `holdingDetailProvider`), and net worth |
| aa | the Bank sync screens, if opened (`bankSyncProvider`) |
| loans, notifications | nothing (no such screens yet), counted only |

Refreshes keep the old data on screen: `HomeNotifier.refresh` keeps its cached
copy, `ActivityFeed.refresh(quiet: true)` sets no loading flag, re-reads as many
rows as are shown and ignores failures, and invalidated
`accountsProvider` / `reviewInboxProvider` keep their previous value while
loading. Also triggered by: app resume (full), and a native outbox change
(transactions + captures, 1s debounce) so a delivered SMS capture appears at
once.

## Battery and background

Foreground only: no connection, timer or poll runs in the background. Updates
while the app is closed are not delivered; they show on resume. Push (FCM)
would be the way to do that later; it needs Firebase and is not implemented.
