# 0032. Saves that survive a weak connection

- Status: Accepted (server side built; web and Android clients to follow)
- Date: 2026-12-10

## Context

Issue #56. On a slow or dropping connection a save shows one error after up to 45 s, a request that timed out after it actually saved shows as failed, and closing the sheet loses the entry. Saving again then risked a duplicate, a second delete answered 404, and an edit made on a stale copy silently overwrote a newer one from another device. The rules below make every write safe to repeat, so the apps can retry and queue without asking the person.

## Decision

**Server (built)**

- **Creates are idempotent by id.** The app makes every id (UUIDv7, ADR 0002) before the first try and reuses it on every retry. A create whose id exists for the same person returns that row with 200 (201 only for the try that made it). Two tries racing past the existence check meet the primary key: the UNIQUE failure is caught and the row re-read, so the answer is the row, never a 500. Another person's id is 409 `CONFLICT` (ID_TAKEN), never theirs. Transactions, accounts, budgets (a create of a deleted budget's id restores it: Undo), recurring series and categories. Capture sync was already idempotent per item.
- **Deletes are idempotent.** Deleting an item that is already deleted returns the same success as the first time (200, or 204 for recurring) for its owner; another person's id is still 404. Restoring a live transaction returns it unchanged. Transactions, accounts, budgets, recurring, Review captures.
- **Edits stay last-write-wins, with an optional check.** A PATCH may send `X-Base-Updated-At: <updatedAt>`, the `updatedAt` of the copy the edit was made from (every row in a response carries it; categories and budgets gained it). If the row changed since, the answer is 409 `CONFLICT` with `current`, the row as it is now, so the app can say "Changed on another device" and offer to keep theirs or reload. If the row already holds exactly the fields sent (a retried edit whose first try landed), it is 200. The check is part of the `UPDATE`'s `WHERE` for every row type, so two devices cannot both pass it; a guarded `UPDATE` that matches nothing is answered from a fresh read (409 with `current`, or 200 for a landed retry). An account edit is a batch (card, credit line, match digits): the account's guarded `UPDATE` goes first, followed by a statement that fails when it changed no row (`GUARD_MISSED`: `select case when changes() = 0 then json('…') end`), so D1 rolls the whole batch back and no other write in it applies. Without a base, an edit writes only the fields it sends (plus what a type switch clears), never the whole row from the copy it read, so a concurrent change to another field is kept. Settings stay last-write-wins (one row, no `updatedAt` in the response yet). A header, not a body field, so request schemas and the typed client do not change.
- **Writes are rate limited per person** (generous: 120 writes and 30 capture syncs a minute) with 429 `RATE_LIMITED` and `Retry-After` (ADR 0016). A retrying client honours `Retry-After`.

**Clients (to build, web and Android)**

1. **Retry with the same id and body:** network errors, timeouts and 5xx, about 3 times with exponential backoff and jitter; per try 8 s to connect and 15 s for the reply, about 25 s overall. 4xx other than 408 and 429 are final.
2. **"Weak connection, still saving…"** after about 3 s; no error while trying.
3. **A timeout after the request was sent is "unknown", not failed.** The same-id retry settles it (create returns the row, delete succeeds, a based edit returns 200 or a conflict).
4. **Pending list.** Still failing: "Save when connection is back" puts the write (method, path, body, base header) in a pending list: on the phone in encrypted storage, on the web in IndexedDB. The item shows "Sending…"; the list is sent on network change, app resume, and in the background (Android WorkManager). A final failure shows "Couldn't save, tap to fix".
5. **Dependency order.** The list is sent in order, and an item waits for anything it needs: a transaction on a new account or category waits until that create has succeeded; an edit or delete waits for the create of the same id. If a create fails for good, the items that need it fail with it, shown together.
6. **Drafts.** An open add or edit sheet is saved as a draft as the person types; after an app kill or a closed tab the app offers "Restore unsaved expense?". A draft is dropped once its save succeeds or the person discards it.
7. **Conflicts.** A queued edit is sent with the base `updatedAt` it was made from. A 409 with `current` asks the person; it is never overwritten silently.

## Consequences

- Retrying is always safe, so the apps can retry without asking and the pending list can be sent as many times as it takes.
- A delete can no longer tell a client "already gone" (404) for its own row; clients that need that can read the row.
- The conflict check costs nothing when unused, and one guarded `UPDATE` when used (plus one tiny statement in the account batch).
- `GUARD_MISSED` relies on `changes()` carrying over between the statements of one D1 batch (one connection, one transaction): proven on local D1 (`saves.d1.test.ts`); check once on production D1.
- Rate limiting adds one small upsert per write (D1 writes, free tier: 100k a day). If the counter fails, the write goes through.
- Still open: the cron or a capture sync changing a row is a "change since" too, which is correct; the client work (items 1 to 7) and the Dart clients.

Sources: Stripe's idempotent requests (client-made keys, retry with the same key), RFC 9110 section 13 (conditional requests; we answer 409 with the current representation instead of 412 so the body carries what changed), Android WorkManager for deferred sends, [D1 limits](https://developers.cloudflare.com/d1/platform/limits/).

## Amendment (2026-12-13): settings and Skip

- `PATCH /api/settings` honours `X-Base-Updated-At` like the other edits: the settings carry `updatedAt` (it was already stored), a stale base is 409 `CONFLICT` with `current`, a retry of an edit that landed is a 200, and without the header the edit is last-write-wins. The "currency is fixed" 409 has no `current`. Clients must send the header (web `settings.ts` and Android `settings_api.dart` did not yet).
- `POST /api/recurring/{id}/skip` takes `X-Occurrence: <YYYY-MM-DD>`, the due date the person saw. If the series is already past that date the answer is the series as it is and nothing is skipped twice; a series behind it is a 409 `CONFLICT` with `current`; without the header it skips whatever is next, as before.
- (2026-12-21) `POST /api/recurring/{id}/post` takes the same `X-Occurrence`: when the series is already past that date and that date was posted, the answer is 200 with that transaction and the series as it is (also when two tries race), so a retry or a second tap posts once; a skipped date or a series behind it is 409 `CONFLICT` with `current`; without the header it posts whatever is next. (Superseded the same day: see the Idempotency-Key amendment below; the API now reads it.)

## Amendment (2026-12-13): kept saves expire after 72 hours

- Saves and drafts kept encrypted after a session ended on its own (web `claimDevice`/`endDeviceSession` in `device-owner.ts`, Android `endSession(keepSaves: true)`) are stamped with the time the session ended (`trace.sessionEndedAt`, `pref.savesEndedAt.v1`). At the next app start or session check 72 hours later, saves, drafts and the encryption key are wiped. Kept saves with no stamp (an older build) are stamped on first sight.
- While the session is ended nothing kept is shown or restored: the sign-in notice says only "Sign in again to send your waiting saves." (no amount, payee or note) and web drafts read as empty until the same person signs in. The notice has a "Forget waiting saves" link that wipes everything at once.
- A revoked session cannot be told from an expired one on the client: Better Auth's `get-session` answers null (and a 401 on other calls) for both, with no reason code. The 72 hour limit therefore applies to both. Telling them apart would need a server-side signal (for example a code on the 401) and is not done.

## Amendment (2026-12-21): the write-safety table

- `apps/api/src/lib/write-safety.ts` lists every non-GET route the app registers with how a repeat stays safe: `client-id`, `base-updated-at`, `repeat-is-success`, `x-occurrence`, `natural`, `not-applicable` (Better Auth) or `manual-only` (not safe to repeat; the client never retries it: the admin announcement send). `write-safety.test.ts` walks `app.routes` and fails on a route with no entry (and on an entry with no route), so a new write route must pick its retry safety before it merges.
- Web twin: `apps/web/src/lib/freshness-guard.test.ts` fails when a `useMutation` has no refresh after success, or a query key root that shows money is missing from `MONEY_KEYS`.

## Amendment (2026-12-21): Idempotency-Key replay for routes that need it

Owner approved after a web check of Stripe's idempotent requests (docs.stripe.com/api/idempotent_requests). A first version replayed on every write; a review showed that breaks released Android builds (they already send `Idempotency-Key`, reused per sheet or screen, treat a 409 without `current` as a hard failure, and re-serialise JSON in the Kotlin worker). Every other write route is already safe by design (client ids, `X-Base-Updated-At`, `X-Occurrence`, natural sets, repeated deletes), so replay now applies only where design cannot help.

- **Replay only for kind `idempotency-key`** in `write-safety.ts` (today `POST /api/admin/announcements`). The `idempotent` middleware (`lib/idempotency.ts`) is mounted after `requireAuth`/`requireAdmin` and the limiter on every write route (tests check the mount and the order), but it looks up the matched route's kind and passes every other route straight through: no claim, no store, no 422 or 503 of ours, so a key a released client sends is never refused or replayed. A new route that cannot be made safe by design picks `idempotency-key` and gets replay.
- **Header** `Idempotency-Key: <1 to 255 visible ASCII characters>`; a malformed key on a replay route is 400. Keys are per person.
- **Table `idempotency_keys`** (migration 0022): primary key `(user_id, key)`, `method`, `path`, `request_hash` (SHA-256 over method, path and query, the canonical body, `X-Base-Updated-At`, `X-Occurrence`), `status` (null while running), `response_body` (JSON, at most 64 KB), `created_at`. Cascades with the user. A rowid table (Drizzle has no `WITHOUT ROWID`).
- **Canonical body:** JSON is parsed and re-written with sorted keys before hashing, so a client that re-serialises the same data (key order, `\/`) keeps its hash; text that is not JSON is hashed as it is.
- **Flow.** A new key is claimed with `INSERT ... ON CONFLICT DO NOTHING` (no read), the handler runs, and one `UPDATE` stores the answer. The handler and the store run under `waitUntil` (and are awaited), so a client that disconnects leaves no stuck claim. A known key with the same method, path and hash and a stored answer replays status and body with `Idempotent-Replayed: true`; the same key with anything else is 422 `IDEMPOTENCY_KEY_REUSED`; a claim still running is 503 `IDEMPOTENCY_IN_PROGRESS` with `Retry-After: 1` (a 5xx, which every client retries); a claim with no answer after 15 s is taken over by one guarded `UPDATE`.
- **Only a 2xx is stored**, as Stripe does (a failed validation is not kept); any other answer, and a body over 64 KB, deletes the claim so a retry runs again. If the table fails the write goes through without the key.
- **Cost.** A keyed new request: two small D1 writes and one SHA-256; a retry: one read. Other routes: nothing. Rows older than 24 hours are deleted by the half-hourly cron, 500 a run.
- **Web** sends a key on every write (`request()`, one per user action, reused on its retries; queued saves keep a `sendKey`). It is a harmless pass-through except on the announcement send, which may now retry safely (the app-control save stays unretried: its version check would turn a landed retry into a false conflict). `IDEMPOTENCY_IN_PROGRESS` is retried; the pending list holds 2 s before sending again.
- **`POST /api/review/transactions/{id}/unconfirm`** (kind `natural`): the Undo of a confirm, so a client confirms at once and undoes on the server. It sets `review_status` from `confirmed` back to `unreviewed` and moves `updatedAt`, exactly what confirm changed. A category rule saved by confirm with `remember` is kept (a preference about the merchant). Already in Review: 200 with the row. Missing, deleted, someone else's or never in Review: 404 `NOT_FOUND`. Answer `{ id, transaction }`.
