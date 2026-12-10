# 0033. Account balances from a rollup kept by triggers

- Status: Accepted
- Date: 2026-12-10

## Context

ADR 0005 derives balances: opening balance plus a sum over the account's transactions. Listing accounts summed every live transaction of the person, and reading one account (after every account create, edit and delete) read the whole list. Measured on a local D1 with 3,000 transactions: 6,002 rows read per balance read. Accounts are read on many screens, and D1 Free allows 5 million rows read a day. A covering index would cut CPU but not rows read: D1 counts every index entry scanned. ADR 0005 allowed a cached balance as an optimisation if a recount stays possible; performance.md rule 8 asks for a rollup as a cache, never the source of truth.

The risk of a stored balance is drift: one write path that forgets to update it (the old app's problem). Transactions are written by the API (create, edit, delete, restore), the recurring cron, capture sync, Review, and by the user-delete cascade.

## Decision

- A table `account_balances (account_id, user_id, delta, n)`: what the live transactions add to the account, and how many there are (incoming transfers too).
- It is kept by **SQLite triggers on `transactions`** (insert, update of type, amount, account_id, to_account_id or deleted_at, and delete), so the cache changes in the same statement as the transaction, whoever writes it. No app code writes it. Removals only `UPDATE` (never insert), so the user-delete cascade cannot re-create a row. Migration 0013 creates the triggers, then backfills with `INSERT OR REPLACE` (wrangler applies trigger bodies correctly; checked on a throwaway local D1).
- Reads: `listAccounts` reads one rollup row per account; `findAccount` reads one account by key (a batch of five keyed selects).
- `account-balances.d1.test.ts` runs every migration on a real local D1, checks the three triggers exist, and that the cache equals a full recount after bulk inserts, create, edits of amount, type and account, delete, repeat delete and restore.

## Consequences

- Rows read for balances: 6,002 → 9 (list) and 2 (one account), with 3,000 transactions. It no longer grows with history.
- Each transaction write also writes one or two rollup rows (rows written, not CPU on the Worker).
- The recount query stays possible and is what the test compares with: the transactions remain the source of truth.
- **Watch:** a migration that rebuilds `transactions` (drizzle-kit does this for some column changes) drops its triggers. The D1 test fails if they are missing; recreate them in that migration and re-run the backfill.
