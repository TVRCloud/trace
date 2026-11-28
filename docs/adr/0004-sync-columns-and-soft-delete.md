# 0004. Sync columns and soft delete

- Status: Proposed
- Date: 2026-11-28

## Context

The phone keeps an offline copy of the user's data. To sync, it has to learn what changed on the server since it last asked, deletes included. A hard delete leaves nothing to tell the phone about.

## Decision

Every table the phone syncs has:
- `created_at` and `updated_at`: integer Unix milliseconds, UTC. The server sets `updated_at` on every write.
- `deleted_at`: integer ms or null. Deleting sets it; the app never removes the row.

Normal queries filter `deleted_at IS NULL`. A cleanup job may purge tombstones after a long retention period, once every device has synced past them.

## Consequences

- The phone pulls "rows changed since cursor" with one indexed query per table: `(user_id, updated_at)`.
- Unique constraints must ignore deleted rows (partial unique indexes `WHERE deleted_at IS NULL`).
- Two writes in the same millisecond can share an `updated_at`. The pull cursor must handle ties; decided in the Phase 2 sync ADR.

Sources: [conflict-safe SQLite sync in React Native](https://dev.to/sathish_daggula/react-native-offline-first-conflict-safe-sqlite-sync-549a), [Turso: local-first sync guide](https://turso.tech/blog/building-local-first-apps-the-complete-guide-to-offline-first-database-sync).
