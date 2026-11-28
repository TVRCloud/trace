# 0012. Batched capture and sync for the mobile app

- Status: Proposed (Phase 2)
- Date: 2026-11-28

## Context

The phone captures bank SMS and notifications all day. One API call per message (the old app's pattern, plus polling) would waste the free plan's 100,000 requests a day and D1's 100,000 rows written a day, and make the app wait on the network.

## Decision

- Parse on the device with `packages/sms-parser`; write the transaction to local SQLite at once.
- Queue changes in a local outbox. One sync request pushes the whole outbox; the server applies it in one atomic `db.batch()`.
- Sync on app open, a few seconds after edits (debounced), and from Android background work (about every 15 minutes at most). No per-message calls, no polling.
- Pull only changes since a cursor, using the `(user_id, updated_at)` indexes.
- Raw SMS text stays on the phone; the server gets parsed fields and a content hash for duplicate detection. (Owner to confirm in Phase 2: the old app uploaded raw text.)

## Consequences

- Roughly 30 to 80 requests per active user per day, independent of message count: well over 1,000 active users fit the free request limit.
- Each transaction insert costs about 6 D1 row writes (row plus 5 indexes), so keep indexes few ([performance rule 6](../performance.md#rules)).
- Sync conflict rules and the cursor format still need deciding before Phase 2 (see [database open issues](../database.md#open-issues)).
