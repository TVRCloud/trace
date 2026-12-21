# Data freshness audit: stale screens, races and repeat writes

Date: 2026-12-21. Read-only audit of the Android app (data layer and every screen that writes), the web app and the API, after the owner reported: "I update something, it looks updated, I go back and return and still see the old value; I update it again and sometimes it errors, sometimes it works."

## Status

2026-12-21: all fixed on develop except D30 (web plan setup stays three requests; a retry is safe). Server and web in 3d3a335a, Android in the commit after it.

## Verdict

The server reads its own writes: one D1 primary (no read replicas, no Sessions API), no KV, no response cache (`cache-control: no-store`, `apps/api/src/lib/api-headers.ts`). Every stale screen comes from the clients: writes that refresh only some of the screens showing the same data, optimistic state kept in a screen's `State`, shared in-flight fetches with no generation check, and the web's `staleTime: 60_000` with `refetchOnWindowFocus: false`. Two server routes are not retry-safe (recurring post) or can return 500 on a retry (budget create).

**Redis / KV: not needed, and it would make this worse.** Workers KV is eventually consistent (up to about 60 s across locations; 1,000 writes a day on the free plan), so caching reads in it causes exactly this bug on the server. Redis is not native to Workers (Upstash, an external hop), nothing is slow enough to need it, and it fixes none of the findings below.

## Root causes

1. No single place refreshes after a write. Each screen invalidates its own subset by hand. The Android `RealtimeDispatcher` knows the dependency map but only runs on resume, a capture and a pending-list flush, never after the app's own saves. The web's `MONEY_KEYS` misses Review, Trends and Weekly.
2. Optimistic state lives in widget `State` (Review's `_pending`, `_gone`, `_confirmKeys`), so it is lost when the screen closes while the provider underneath keeps the pre-write list.
3. Shared in-flight fetches (Android Home `_inFlight`, `AccountsLoader`) have no generation: a refresh asked for after a write can get an answer read before it.
4. Tabs stay mounted (`StatefulShellRoute`), so autoDispose providers on them (Plan, today's date) never refresh by themselves.
5. Buttons re-enable before fresh data arrives (web `onSuccess` returns nothing; Android row guards end when the call returns), which invites a second tap.
6. The API has no `Idempotency-Key` handling. Retry safety rests on each route (client ids, `alreadyApplied`, `X-Occurrence`); the app's keys do nothing.

## Findings

Severity: High = wrong money or duplicate data, or the owner's exact symptom on a common path. Medium = stale screen until refresh, or an error on a repeat. Low = edge cases.

### High

- **D1 Review waits 15 s, then forgets** (Android). `features/review/review_screen.dart:118` sends confirm and remove only after the Undo snackbar closes; the hidden rows live in the screen's `State`; `reviewInboxProvider` (`core/providers.dart:191`) is cached and not refetched on open. Leave and come back: the item is there again. A second tap sends again: confirm after remove is 404 ("isn't waiting in Review"), remove after confirm deletes the confirmed payment. Under TalkBack nothing is sent until the screen is left. Fix: an app-level pending notifier that the inbox is filtered through and that keeps the keys; leaving sends at once; refetch on open.
- **D2 Recurring "Add" can post next month's bill** (API, Android, web). `apps/api/src/modules/recurring/recurring.posting.ts:72` `postNext` posts whatever is due now. A second tap before the list refetches, or a retry after a landed request whose answer was lost, posts the next occurrence. Fix: send `X-Occurrence` on post (as skip does), answer the existing row when that date is already posted, apply the returned series at once.
- **D3 Transaction writes refresh only part of the app** (Android). `features/activity/add_transaction_flow.dart:137-154` refreshes accounts, Home and Transactions; Plan, Budgets, Bills, Credit cards, Weekly recap, Trends and Review stay old until pull to refresh or a resume after 90 s. Fix: every write goes through one `afterWrite(resources)` that calls the dispatcher.
- **D4 Review writes refresh only Review and Home** (Android). `review_screen.dart:98` `_reload`: Accounts balances, Transactions ("Waiting for review" stays), Plan and Budgets stay old; editing that row then gives a 409. Fix: same `afterWrite`.
- **D5 "Today" freezes while the app stays in memory** (Android). `core/dates.dart:162` reads the clock once and the tabs keep it alive; `PlanMonth` and `BudgetsMonth` keep their first month. After midnight New entry defaults to yesterday, so rows are saved on the wrong day; after the 1st, Plan and Budgets stay on last month. Fix: invalidate at local midnight and on resume; move the month notifiers on when the month changes.
- **D6 Web: deleting a payment never refreshes Review** (web). `apps/web/src/hooks/use-transaction-actions.ts:15`, `lib/transactions.ts:55` (`MONEY_KEYS` has no `["review"]`). "Not mine" leaves the row; Confirm on it is 404. Fix: add `["review"]`.

### Medium

- **D7 Home refresh can return pre-write data** (Android). `core/home.dart:309` `_inFlight ??=`. Fix: a generation counter; a refresh asked for after the in-flight one started runs once more.
- **D8 AccountsLoader keeps a pre-write list as fresh** (Android). `core/accounts.dart:38,56`: `clear()` doesn't drop the in-flight load, which then stores the old list with a new time for 10 s. Fix: a generation bumped by `clear()`.
- **D9 New id after an unknown timeout duplicates** (Android). `add_transaction_actions.dart:83`, `account_sheet_save.dart:144`, `categories_screen.dart:308`: changing a field after "may have saved" makes a new id, so a second save can add a second transaction or account (a budget gets 409). Fix: keep the id after an unknown result.
- **D10 Edits from a stale row get 409** (Android, web). Stale `X-Base-Updated-At` from rows the fixes above leave old; also Confirm then Edit in the detail sheet (`ledger_detail_sheet.dart:148-163`) and the web edit form (`transaction-detail.tsx:49-56`). Fix: take `updatedAt` from the confirm answer; open edit on the latest row.
- **D11 Category changes don't reach Home, Budgets, Plan, Trends** (Android). `features/settings/categories_screen.dart:234`. Fix: `afterWrite(categories)`.
- **D12 Time zone and week start leave Home, Plan, Weekly, Budgets old** (Android). `features/settings/preference_rows.dart:102`. Fix: same refresh as `spendLimitRow`.
- **D13 Account writes don't refresh Plan; reorder doesn't refresh Home** (Android `account_sheet_save.dart:94`, `accounts_screen.dart:120`, `account_order_sheet.dart:62`; web `use-account-actions.ts:22-26`). Fix: `afterWrite(accounts)`; web adds `["plan"]`.
- **D14 Budget writes don't refresh Plan** (Android `budgets_screen.dart:89`, `budget_sheet.dart:434`). Fix: `afterWrite(budgets)`.
- **D15 Extra SMS senders and Bank apps drop changes** (Android `sender_allowlist_screen.dart:94-128`, `bank_apps_screen.dart:32`). Removing a sender says "Removed" with Undo but nothing is saved until Done; back throws it away; Done has no guard (a double tap pops two screens); a failed Bank apps save leaves Done dead. Fix: save on each change, guard and catch Done.
- **D16 Bell dot stays on** (Android `core/notifications.dart:105,140`, `notifications_screen.dart:232`). Opening a notification that goes to a tab disposes the inbox before the dot is synced; a Home fetch started earlier sets it back. Fix: sync through the container; ignore an older overview.
- **D17 Activity refresh after a write fails silently** (Android `core/providers.dart:439`, `quiet: true`). Fix: mark the list stale or retry once.
- **D18 Resume never reloads categories, settings, notifications, trends** (Android `realtime_dispatcher.dart:66-97`). Changes made on the web show only after a restart. Fix: add them to `requestFull`.
- **D19 Offline fallback answers old copies as fresh** (Android `accounts.dart:46`, `categories.dart:28`). Fix: return the error when a fresh in-memory value exists, or mark it stale.
- **D20 Web: Trends and Weekly never refreshed after money writes; recurring skips Plan** (`lib/transactions.ts:55`, `use-recurring-actions.ts:16-19`). Fix: add `["trends"]`, `["weekly-review"]` to `MONEY_KEYS`, `["plan"]` to recurring.
- **D21 Web: buttons re-enable before the refetch** (`use-review-actions.ts:15-21`, `use-budget-actions.ts:14-19`, `use-recurring-actions.ts:16-19`, `use-transaction-actions.ts:15`). Fix: return the invalidate promises from `onSuccess`, or remove the row from the cache at once.
- **D22 Web: a Review refile is not refreshed if the confirm fails** (`needs-review-row.tsx:38-50`). Fix: refresh after the refile.

### Low

- D23 Wallet long-press archive has no busy guard and skips `SaveRunner` (`accounts_screen.dart:127`).
- D24 Bank messages switches move only after the native call (`bank_messages_screen.dart:48`); notification settings drop a second tap while saving (`notification_settings_screen.dart:222`); Mark all read has no guard (`notifications_screen.dart:47,153`).
- D25 Plan your month takes its starting values from session-long caches (`plan_setup_sheet.dart:97,147`): changes made on the web are compared against old values.
- D26 Saved first Activity page keeps the cursor of a longer re-read (`providers.dart:385`): Load more skips rows on an offline cold start.
- D27 A save queued during a flush waits for the next trigger (`pending_writes.dart:411,467`).
- D28 Categories from a sign-in still in flight can be written into the next account's cache (`categories.dart:22-25`).
- D29 Web: no refetch on focus, so captures from the phone and cron bills don't appear on an open Review or Bills tab (`query-client.ts:52`).
- D30 Web: plan setup is three requests (`use-plan-setup-save.ts:15-21`), can half-apply; a retry is safe.
- D31 API: confirm with "remember" writes twice outside a batch (`review.service.ts:54-67`); budget create retry can 500 on the unique index (`budgets.service.ts:185`); review writes answer only ids.
- D32 Web: "Verify your email" can stay up to 5 min after verifying elsewhere (Better Auth cookie cache, `auth.ts:127`).
- D33 Docs and comments claim `Idempotency-Key` safety the API doesn't give (`recurring_actions.dart:21`, `lib/core/offline/CLAUDE.md`).

## Fix order

1. **Android refresh after every write** (D3, D4, D11 to D14, D18): one `afterWrite(resources)` helper over `RealtimeDispatcher` (run at once, not debounced), used by every save, delete, confirm and settings change; `requestFull` also covers categories, settings, notifications and trends.
2. **Android fetch rules** (D7, D8, D17, D19, D16): generations on Home and `AccountsLoader`, stale flag on a failed post-write refresh, the bell dot.
3. **Android Review** (D1): app-level pending notifier, keys kept, send on leave, refetch on open.
4. **Recurring post** (D2): `X-Occurrence` on post, server answers the posted row; Android and web send it.
5. **Today and month** (D5): midnight and resume invalidation, month notifiers move on.
6. **Repeat-safety** (D9, D10, D15, D23, D24): keep ids after unknown, `updatedAt` from answers, guards.
7. **Web** (D6, D20, D21, D22, D29, D13 web): query keys, pending until refetch, focus refetch for Review, counts and Bills.
8. **API small** (D31, D32, D33) and the Low items.

## Web research check (2026-12-21)

Owner asked whether the fix is the right approach. Checked against current docs:

- **Refresh by what changed** is the standard pattern: RTK Query tags (queries provide tags, mutations invalidate them; only watched queries refetch, unwatched ones reload on next use) and TanStack Query's invalidation from mutations. Our `afterWrite(resources)` map is the same idea, kept by hand. Gap: nothing enforces that a new save calls it.
- **Returning the invalidation promise** so the button stays busy until fresh data lands is the documented TanStack pattern (with the trade-off that the button stays busy longer). Done on web; on Android the refresh is deliberately not awaited in save paths (toast first), with Review rows hidden by the pending notifier instead.
- **Riverpod 3**: invalidate when the new value is not needed, refresh when it is; Riverpod 3 adds experimental `Mutation` objects (in-progress, success, failure state kept out of the data provider) and experimental offline persistence. Both are marked experimental (the API may change without a major version), so not adopted now.
- **Idempotency**: Stripe's design stores the first answer per key (with the request parameters, about 24 h) and replays it. Trace instead makes each route safe by itself (client ids, `alreadyApplied`, `X-Occurrence`). Equivalent for today's routes; a generic key table in D1 (insert-if-absent on the key, store the answer) would protect future routes automatically.
- **Delayed commit with Undo** (Gmail's undo send) is an accepted pattern when it also commits when the person leaves, and when Undo says so if the timer already won. Review now does both. Immediate commit with a server undo is the alternative for frequent actions.
- **Workers KV** is eventually consistent (cached at the edge, 60 s default cache TTL); D1 replicas need the Sessions API, and without it every query runs on the primary. Trace uses neither, so reads after writes are fresh. A KV or Redis cache would add stale reads.
- **Local-first sync** (PowerSync with Drift, a local SQLite kept in step with the server) is the heavier option for offline writes and several devices editing; a server-state cache is enough for an online-first app with the server as the source of truth. Not needed now.

Sources: redux-toolkit.js.org/rtk-query/usage/automated-refetching; tanstack.com/query/latest/docs/framework/react/guides/invalidations-from-mutations; tkdodo.eu/automatic-query-invalidation-after-mutations; riverpod.dev/docs/essentials/faq; riverpod.dev/docs/concepts2/mutations; riverpod.dev/docs/concepts2/offline; docs.stripe.com/api/idempotent_requests; stripe.com/blog/idempotency; dev.to/mohamedelgohary/undo-send-is-a-delay-not-an-undo-2og2; developers.cloudflare.com/kv/concepts/how-kv-works; developers.cloudflare.com/d1/best-practices/read-replication; powersync.com/blog/how-local-first-simplifies-flutter-state-management.

Next steps from this: (1) a test that fails when a write skips `afterWrite` (cheap, stops regressions); (2) a generic Idempotency-Key table in D1 when new write routes are added; (3) Review Undo as a server unconfirm, optional.
