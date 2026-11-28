# 0002. UUIDv7 ids

- Status: Accepted
- Date: 2026-11-28

## Context

The phone must create rows offline and sync them later, so ids can't come from a server counter. Random UUIDv4 keys make SQLite inserts much slower because new keys land all over the index.

## Decision

Every app table uses `id TEXT PRIMARY KEY` holding a UUIDv7, made by whichever side creates the row (phone or server). Better Auth is set to generate UUIDv7 ids too, so all ids look the same.

## Consequences

- Offline creation with no clashes, and retries are safe: the same id twice is the same row.
- UUIDv7 starts with a timestamp, so new keys are appended near the end of the index and inserts stay close to integer-key speed.
- Text ids take more space than integers. Fine at personal-finance scale.
- The id reveals roughly when the row was made. Acceptable; ids aren't secret.
- A device with a wrong clock produces ids out of order. That affects only index locality, not correctness.

Sources: [UUIDs are bad for index performance, enter UUIDv7](https://dev.to/vdorot/uuids-are-bad-for-database-index-performance-enter-uuid7-4pbj), [The perils of UUID primary keys in SQLite](https://andersmurphy.com/2026/06/05/the-perils-of-uuid-primary-keys-in-sqlite.html).
