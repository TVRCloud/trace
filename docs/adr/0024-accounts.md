# 0024. Accounts: parity with the old app, plus safer rules

- Status: Accepted
- Date: 2026-11-28

## Context

Accounts is the first Phase 1 money feature (issue #18). The owner asked for everything the old app had, with the same layout, improved where research shows a better way. The old app had six types (bank, cash, wallet, savings, investment, credit card), card details (network, name on card, last 4, limit, bill and due day), bank-message digits for SMS matching, archive with Undo, and no delete or reordering. It stored a running balance and never let people set a starting one, so every account began at ₹0. Its archived list on mobile was always empty (it sent `includeArchived=1`; the server checked `"true"`).

## Decision

- **Types:** all six old types. `savings` and `investment` come back (earlier we folded them into bank and a later holdings table); the hero's split bar needs them.
- **Card details now, not in Phase 3:** `account_cards`, one row per credit card account. Statements, dues and rewards stay in Phase 3 in their own tables.
- **Bank-message digits:** `account_match_digits`, up to 10 per account, indexed by `(user_id, digits)` for Phase 2 capture.
- **Balance:** derived (ADR 0005). The opening balance can be set and changed; since nothing is stored, changing it is safe. Below 0 means owed; a card form asks "amount you owe" and stores it negative.
- **Archive is the main action; delete only when unused.** An account any live transaction uses can't be deleted: 409 `IN_USE`, "Archive it instead" (until 2026-12-11 soft-deleted ones counted too; see the amendment). This is YNAB's and Monarch's rule: history can never break.
- **Order:** people can drag accounts into their own order (`sort_order`, `PUT /api/accounts/order`).
- **Colour:** a `rowColors` token key, not a hex value, so it works in light and dark. The old app's eight swatches are exactly those tokens.
- **Net worth trend without snapshots:** because balances are derived, net worth on any past day is today's total minus later changes. `GET /api/accounts/net-worth` returns the daily changes; the apps draw 1M, 3M, 1Y and All from them. Opening balances count from the start.
- **Retries:** the app makes the id, so a repeated create returns the same account.
- **CSRF:** signed-in writes refuse a browser Origin other than the web app, and need JSON (`rejectCrossOrigin`). The mobile app sends no Origin. Since 2026-12-13 a browser's `Sec-Fetch-Site: cross-site` is refused too, even when Origin looks right (same-origin, same-site, none and a missing header pass).
- **Limit:** 100 accounts per person, so every list stays one cheap query.
- **Mobile reads the API directly** until Phase 2 sync gives it a local copy.

## Consequences

- One `GET /api/accounts` returns every account with its balance in one D1 round trip (four statements in a batch).
- Links to features not built yet (Lent and borrowed, Transfer, Cash details) show "Coming soon" until those land, so the layout matches the old app from day one.
- If a person has thousands of transactions per account, the balance SUM may need a cached total later; it would be an optimisation, never the source of truth.

## Amendment (2026-12-11): delete follows hasTransactions

The API's `hasTransactions` came from the balance rollup (live transactions only, ADR 0033) while delete also counted soft-deleted ones, so an account whose transactions were all deleted showed Delete and was then refused. Now delete follows exactly `hasTransactions`: an account no live transaction uses (incoming transfers count) can be deleted. Its own deleted expenses and income (the Undo trash) are removed for good in the same batch. Deleted transfers stay, because they are also the other account's history; restoring a transaction is refused (404) when its account, or a transfer's other account, is deleted, checked inside the restore's UPDATE. Foreign keys allow it: accounts are soft-deleted, so nothing that points at them breaks. The account's UPDATE checks the rollup in the same statement, then `GUARD_MISSED` (ADR 0032), so a transaction added between the read and the write stops the whole delete. Clients show Delete only when `hasTransactions` is false.
