# Performance

Speed is the main reason Trace exists: the old app was slow to load and laggy. Every design and code review checks against this page. If a change breaks a rule here, it needs an ADR explaining why.

## Budgets

Targets to measure against once screens exist. CI should enforce the bundle budget.

| What | Budget |
|---|---|
| Web: JavaScript on first load | ≤ 150 KB gzip (scaffold today: 76 KB) |
| Web: repeat visit, first screen with data | Shown from cache at once, then refreshed |
| API: server time for list and home endpoints | p95 ≤ 100 ms |
| Network round trips to show a screen | 1 (screens get one endpoint shaped for them) |
| Mobile: first screen after launch | From local SQLite, no network wait, ≤ 1 s |
| Transaction list page | 50 rows per page, keyset paging |

## Rules

Each rule comes from a measured cause in the old app (`expense-tracker`, investigated 2026-11-28; file references are in that repo).

| # | Rule | Old app problem it prevents |
|---|---|---|
| 1 | **No "refetch everything".** Refresh only the queries a change touches. No live stream that reconnects every minute and reloads all data | Each tab held an SSE stream that the server closed every 60 s; every reconnect invalidated all cached queries (`RealtimeSync.tsx`, `api/events/route.ts`) |
| 2 | **One request per screen.** Endpoints are shaped for screens (e.g. one `home` call), not one per widget | Home on mobile made 6+ calls; web layout made extra calls (`CommandPalette.tsx`) |
| 3 | **Cache-first.** Web keeps the TanStack Query cache in IndexedDB; mobile reads local SQLite first. Show cached data at once, refresh in the background | Web pages fetched only after JS loaded, with an empty screen until then |
| 4 | **Keyset paging, no total counts.** Lists page on `(local_date, occurred_at, id)` with an index made for it. Never `OFFSET`, never "load more" by raising the limit, never `COUNT(*)` for a list | "Load more" re-read 50, 100, 150… rows and counted the user's whole history each time (`transaction-query.ts`) |
| 5 | **Store what queries filter on.** `local_date` is a column, not calculated in the query | Activity date was computed at query time, so indexes couldn't serve it (`stats-service.ts`) |
| 6 | **Few, exact indexes.** Each index serves a named query; check new queries with `EXPLAIN QUERY PLAN` | About 20 indexes on transactions slowed every write; `$ne` filters used indexes badly |
| 7 | **No writes on read.** A GET never writes (settings and categories seed only for a person who has none, once) | Net worth wrote a snapshot on every GET (`net-worth.ts`) |
| 8 | **Derived numbers: measure, then cache.** Balances and totals are computed from indexed data ([ADR 0005](adr/0005-derived-balances-and-local-date.md)). If one gets slow, add a rollup table as a cache, never as the source of truth. Account balances are such a cache, kept by triggers ([ADR 0033](adr/0033-account-balance-rollup.md)) | Stats and subscription detection rescanned history on every read; Redis cache cleared on every edit |
| 9a | **Same origin.** The browser calls `/api` on the `app` origin, forwarded to `api` over a service binding: no CORS preflight ([ADR 0011](adr/0011-separate-app-and-api-workers.md)) | — |
| 9b | **Batch mobile sync.** Captured messages sync in batches, never one call per message ([ADR 0012](adr/0012-batched-capture-sync.md)) | Old mobile app posted each capture and polled every 25 s |
| 9 | **Cheap auth.** Session read from a signed cookie cache (5 min) by `lib/session.ts`, without running Better Auth or the database ([ADR 0014](adr/0014-fast-session-check.md)) | Every API route did a Mongo session lookup; a 30 s in-memory patch was added later (`session-cache.ts`) |
| 10 | **Light app shell.** Few global providers; native `fetch` (the Hono client) not axios; charts and other heavy screens load on demand; one variable font; no page-transition animation library on every route | 6 global providers, `motion` on every page, axios, 7 font weights, blur effects |
| 11 | **Jobs out of the request path.** Scheduled work runs in Cron Triggers, never in the web server | 9 timers ran inside the web server, including a pass over all users every 3 hours (`server.ts`) |
| 12 | **Batch writes.** Bulk work (imports, sync push) uses `db.batch()` in chunks, not one row at a time | CSV import wrote rows one at a time (`docs/backup.md`) |

## D1 Free limits

- **Rows read: 5 million a day.** Count rows read, not just time: an `exists (... )` or a keyed read instead of a `count(*)` or a scan of the person's history. D1 counts every index entry scanned, so a covering index does not lower rows read.
- **50 queries per Worker invocation** (a `db.batch()` is one). Long loops, the cron above all, budget their queries (`CRON_QUERY_BUDGET`).
- Measure in a `*.d1.test.ts` with `meter()` from `apps/api/src/test/d1-harness.ts` (D1's own `rows_read` and the query count).

## How to check

- **Queries:** run `EXPLAIN QUERY PLAN` through `wrangler d1 execute --local`. Expect `SEARCH ... USING INDEX`, never `SCAN` on a user table, and no `USE TEMP B-TREE FOR ORDER BY` on list queries.
- **Bundle:** `pnpm --filter @trace/web build` prints sizes. Keep within budget.
- **API timing:** Workers analytics and the `http.request` log line's `durationMs` (ADR 0019). No Sentry tracing (free plan, CPU).
