# 0005. Derived balances and local date

- Status: Proposed
- Date: 2026-11-28

## Context

The old app stored a running `balance` on each account and changed it on every transaction write, edit and delete. That needed extra code paths (a `balanceApplied` flag, a recalculate endpoint) and drifted when a path was missed. It also grouped by day with time-zone maths at query time.

## Decision

- Accounts store an `opening_balance`. The current balance is computed: opening balance + income − expenses ± transfers, from an index on `(user_id, account_id, local_date)`. With offline sync, a stored balance would also conflict between devices; a derived one can't.
- Each transaction stores `occurred_at` (exact instant) and `local_date` (`YYYY-MM-DD` in the user's time zone at that moment). Day, week and month views read `local_date` ranges.

## Consequences

- No balance drift and no recalculate tool; edits and deletes are plain row changes.
- Balance reads cost a SUM. At personal scale (thousands of rows per account) this is fast. If it ever isn't, add a cached balance as an optimisation, not as the source of truth.
- `local_date` doesn't change if the user later moves time zone. That's the intended behaviour: a coffee bought on 3 March stays on 3 March.
