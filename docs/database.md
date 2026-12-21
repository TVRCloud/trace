# Database

Status: **Phase 1 tables approved (2026-11-28) and in the schema.** Source: `packages/db/src/schema/` (`auth.ts` for Better Auth, `app.ts` for app tables). Migration: `apps/api/drizzle/0000_init.sql`.

The server database is Cloudflare D1 (SQLite). The phone may keep a copy of the user's rows (Flutter app, Phase 2) with the same table shapes, so the schema lives once in `packages/db` and both apps import it.

## Rules for every table

These come from the ADRs in [adr/](adr/). Each table follows them unless it says otherwise.

| Rule | What it means | Why | ADR |
|---|---|---|---|
| UUIDv7 text ids | `id TEXT PRIMARY KEY`, created on the device or server | Phone can create rows offline with no clash; time-ordered so inserts stay fast | [0002](adr/0002-uuidv7-ids.md) |
| Money as integer minor units | `INTEGER`, paise for INR. Never `REAL` | No float rounding errors | [0003](adr/0003-money-integer-minor-units.md) |
| Timestamps as integer ms | `created_at`, `updated_at`: Unix ms, UTC | Cheap to compare and index, same on phone and server | [0004](adr/0004-sync-columns-and-soft-delete.md) |
| Soft delete | `deleted_at INTEGER NULL`. A delete sets it; rows are never removed by the app | The phone must learn about deletes during sync | [0004](adr/0004-sync-columns-and-soft-delete.md) |
| Owned by a user | `user_id TEXT NOT NULL` → `user.id`, `ON DELETE CASCADE` | Every query is scoped by user; deleting an account removes its data in one statement (`schema-cascade.test.ts` fails if a table lacks it) | [0031](adr/0031-delete-account.md) |
| Indexes start with `user_id` | Composite indexes lead with `user_id` | All reads are per user | |
| snake_case columns | Drizzle maps them to camelCase in TypeScript | SQL convention | |
| Calendar days as text | `YYYY-MM-DD`, in the user's time zone | A day doesn't move when the user travels; month and day grouping is a plain index range | [0005](adr/0005-derived-balances-and-local-date.md) |

## Phase 1 tables

### Auth tables (Better Auth)

Owned by Better Auth. We don't add product fields to them; user preferences live in `user_settings`.

| Table | Fields |
|---|---|
| `user` | id, name, email (unique), email_verified (set by the emailed link; soft, never blocks sign-in; migration 0016 marked every account made before it verified, ADR 0034), image, role (`user` or `admin`, default `user`; set only with `pnpm --filter @trace/api admin:grant`, ADR 0020), created_at, updated_at |
| `session` | id, user_id, token (unique), expires_at, ip_address, user_agent, created_at, updated_at |
| `account` | (`password` hash is rehashed on sign-in when it has fewer iterations than now, ADR 0009) id, user_id, account_id, provider_id, password (hash), access_token, refresh_token, id_token, access_token_expires_at, refresh_token_expires_at, scope, created_at, updated_at |
| `verification` | id, identifier, value, expires_at, created_at, updated_at (password reset and other one-time tokens; a reset row's `value` is the user id; email verification links are signed tokens with no row). A deleted account's rows (`value` = its id, or `identifier` = its email) are removed with it |
| `rate_limit` | id, key, count, last_request. Keeps login rate limits in D1 so they hold across Worker isolates. The API's per-person write limits share it (`lib/rate-limit.ts`, keys `api:<bucket>:<user id>`, `last_request` holds when the one-minute window started), and so do the per-person mail caps (`lib/mail/deliver.ts`, keys `mail:<reset or verify>:<user id>`, 15-minute window) and the mail day cap (key `mail:day:<YYYY-MM-DD>` UTC, one counter for verify and reset mails; its `last_request` is the end of that day, so it survives pruning until the day is over). Better Auth deletes rows whose `last_request` is older than its longest rule window, now 1 hour (sign-up), so every other window here is at most 1 hour. Keys with a user id are deleted with the account (`forgetUser`) |

Sign-up works the same from web and mobile: both call Better Auth's email and password endpoints. The Flutter app reads the session cookie from `Set-Cookie` and keeps it in encrypted native storage (ADR 0026).

### `user_settings` (one row per user)

| Field | Type | Notes |
|---|---|---|
| user_id | text PK → user | |
| base_currency | text, default `INR` | ISO 4217 code. Locked once money data exists (rule carried from old app) |
| timezone | text, default `Asia/Kolkata` | IANA zone; decides `local_date` and where a day starts |
| week_starts_on | integer, default `1` | 0 Sunday to 6 Saturday |
| daily_limit, weekly_limit | integer, nullable | Optional spend limits in minor units (issue #42, migration 0009). Null means none |
| monthly_income | integer, nullable | Take-home pay a month in minor units for the money plan (ADR 0036, migration 0017). Null: the plan uses the last 3 full months' income averaged |
| split_needs, split_wants, split_savings | integer, nullable | The needs / wants / savings split in whole percents adding up to 100 (zod checks it). All three null: split off |
| updated_at | integer ms | Returned as `updatedAt`; the base of the settings conflict check (`X-Base-Updated-At`, ADR 0032 amendment) |

Index: `(timezone)` (migration 0019), so the notifications cron finds people by time zone.

Created with these defaults at sign-up, together with the default categories (`lib/user-setup.ts`); people who signed up earlier get them on their first read, and only then (a read that finds the row never writes). `base_currency` can't change once an account has a balance or any transaction exists: two `exists` checks, a row or two read, not a count. Overview, weekly review and recurring read only time zone, week start and limits by primary key (`getDaySettings`, one row).

Theme, language and other display choices stay on the device, not in the database.

### `accounts`

| Field | Type | Notes |
|---|---|---|
| id | text PK | UUIDv7 |
| user_id | text → user | |
| name | text | |
| type | text: `bank`, `cash`, `wallet`, `savings`, `investment`, `credit_card` | All six old types ([0024](adr/0024-accounts.md)). Fixed once created |
| opening_balance | integer | Minor units, can be negative (owed). Balance shown = opening balance + transactions ([0005](adr/0005-derived-balances-and-local-date.md)); editable |
| color | text, nullable | A `rowColors` token key (`ACCOUNT_COLORS`), never hex; empty uses the type's colour |
| institution | text, nullable | The bank or provider: an id from `INSTITUTION_IDS` (`packages/shared/src/institutions.ts`, same list in the Android app), null when not known. No CHECK, so adding a bank needs no migration. A credit card shares a limit only with a card of the same institution; null on either side is allowed (ADR 0028 amendment). Migration 0015 adds it and fills it from the name for bank, savings and card accounts on the clearest hints (hdfc, icici, sbi, axis, kotak, idfc, indusind, amex or "american express", hsbc), matched as whole words (lower-cased, `- _ . , ( ) / &` read as spaces, so "HDFC-Card" is hdfc and "Taxis Wallet" is none), then clears the bank on every card of a credit line that would hold two banks, without touching `updated_at` |
| icon | text, nullable | Unused for now: the icon follows the type |
| counts_as_savings | integer (boolean), default 0 | Money moved in counts as saved in the money plan, money moved out to a spending account (not a card) as taken out (ADR 0036). Migration 0017 turned it on for investment accounts and for savings accounts with no live `type = 'income'` transaction on the account in the 90 days before it ran (`local_date >= date('now', '-90 days')`, D1's clock in UTC, compared with the person's local dates, so the edge can be a day off). Transfers in (a salary moved over) don't count as income for this rule. New accounts: on for investment only, unless sent. A credit card can never count as savings (400 on `countsAsSavings`) |
| sort_order | integer, default 0 | The person's order (drag to reorder) |
| archived_at | integer ms, nullable | Hidden from pickers and net worth, kept in history |
| created_at, updated_at, deleted_at | integer ms | |

Index: `(user_id, deleted_at, sort_order)`. Delete (soft) only when no transaction uses the account; otherwise archive ([0024](adr/0024-accounts.md)). At most 100 per user.

### `account_balances` (ADR 0033)

A cache of what each account's live transactions add to its opening balance, so reading balances does not scan the transactions. Never written by app code: three SQLite triggers on `transactions` (insert, update of type/amount/accounts/deleted_at, delete) keep it in the same statement as every write, whoever makes it (API, cron, capture sync, Review). Migration 0012 (table) and 0013 (triggers and backfill). `account-balances.d1.test.ts` checks the triggers exist and the cache equals a full recount.

| Field | Type | Notes |
|---|---|---|
| account_id | text PK → accounts, cascade | |
| user_id | text → user, cascade | |
| delta | integer, default 0 | Income in, expense and transfers out, incoming transfers in (minor units) |
| n | integer, default 0 | Live transactions touching the account (incoming transfers too): `hasTransactions` |

Index: `(user_id)`. Balance = `opening_balance + delta`. A migration that rebuilds `transactions` drops the triggers and must create them again.

### `category_month_totals` and `transfer_month_totals` (ADR 0036 v2)

Caches of each person's live transactions by calendar month (`substr(local_date, 1, 7)`), for Trends and other multi-month reads, so they read about 50 rows a month instead of every transaction. `transactions` stays the source of truth. Never written by app code: six SQLite triggers on `transactions` (`transactions_cmt_*` and `transactions_tmt_*`: insert; update of type, amount, account, to account, category, local date or deleted_at; delete) keep them in the same statement as every write, whoever makes it. Removals only update (never insert), and a `WHEN` clause skips edits that change nothing relevant (a payee or note edit writes nothing). A custom month start day is put together at read time, so changing it rebuilds nothing. Migration 0018 (both tables `WITHOUT ROWID`, the triggers, then an `INSERT OR REPLACE` backfill). `month-totals.d1.test.ts` runs 500 seeded random writes against a full recount; `pnpm --filter @trace/api rollup:check` (read-only) compares both tables and `account_balances` with a recount on the real D1 and counts the nine triggers.

`category_month_totals`: primary key `(user_id, month, category_id, account_id, type)`; `type` is `expense` or `income` (an income row in a spending category is a refund, wave 3c); `amount` (minor units, default 0), `n` (live rows, default 0). Only `user_id` has a foreign key (cascade); category and account are joined at read time (categories are never hard-deleted, an account only with no live rows). Rows with `n = 0` are ignored.

`transfer_month_totals`: primary key `(user_id, month, account_id, to_account_id)`; `amount`, `n` as above.

The primary key is the only index: a read of `(user_id, month)` is a prefix range. Each write adds about 1 row written (2 for an edit of amount, category, date or account), none for a payee or note edit. A migration that rebuilds `transactions` drops all nine triggers and must create them again and re-run both backfills.

### `credit_lines`

A bank's credit limit ([0028](adr/0028-credit-lines.md)). Every credit card is on exactly one line: cards that share a limit point at the same line, any other card has a line of its own. Removed with its last card.

| Field | Type | Notes |
|---|---|---|
| id | text PK | UUIDv7; a migrated card's line has the card's account id |
| user_id | text → user | |
| credit_limit | integer, nullable | Minor units, > 0 |
| bill_day, due_day | integer, nullable | Day of the month, 1 to 31. Used by cards with `bill_together` |
| created_at, updated_at | integer ms | |

Index: `(user_id)`.

### `account_cards`

Card details for a `credit_card` account, one row per card. The limit lives on the card's credit line. Statements, dues and rewards come in Phase 3.

| Field | Type | Notes |
|---|---|---|
| account_id | text PK → accounts, cascade | |
| user_id | text → user | |
| network | text, nullable | `visa`, `mastercard`, `amex`, `rupay`, `discover`, `diners` |
| name_on_card | text, nullable | Up to 60 characters |
| last_four | text, nullable | 4 digits (check) |
| credit_line_id | text → credit_lines | Required. Cards with the same line share one limit |
| bill_together | integer (boolean), default 0 | 1: the card uses its line's bill and due day |
| bill_day, due_day | integer, nullable | The card's own days (null when `bill_together`), 1 to 31 |
| updated_at | integer ms | |

### `account_match_digits`

Last 4 digits that bank messages use for an account (Phase 2 SMS capture matches on them). Up to 10 per account.

| Field | Type | Notes |
|---|---|---|
| account_id | text → accounts, cascade | Primary key with `digits` |
| user_id | text → user | |
| digits | text | 4 digits (check) |

Index: `(user_id, digits)` for matching a message to an account.

### `categories`

**New compared with the old app.** The old app stored category names as free text on each row. That led to alias tables to fix spellings, and a rename meant rewriting every row.

| Field | Type | Notes |
|---|---|---|
| id | text PK | |
| user_id | text → user | |
| kind | text: `expense`, `income` | |
| name | text | |
| parent_id | text → categories, nullable | One level of subcategory |
| icon | text, nullable | An icon key (`CATEGORY_ICONS`); each app maps it to Lucide |
| color | text, nullable | A `rowColors` token key |
| bucket | text, nullable: `need`, `want`, `savings` | The money plan's bucket (ADR 0036, migration 0017), spending categories only (the API refuses it on income). Null is "not sorted"; a subcategory with null uses its parent's. No CHECK, like `accounts.institution`. Migration 0017 filled it by name on top-level spending categories (needs: Groceries, Transport, Fuel, Bills, Utilities, Rent, Health, Education, EMI; wants: Food, Shopping, Travel, Entertainment, Subscriptions; savings: Investments; Other stays null), matched on the lower-cased, trimmed name only: a renamed default ("Eating out"), a custom category and every subcategory stay not sorted until the person sorts them in the plan setup. `updated_at` is left alone |
| sort_order | integer, default 0 | |
| archived_at | integer ms, nullable | Out of pickers, kept for history; never deleted |
| created_at, updated_at, deleted_at | integer ms | |

Unique names among live rows: `(user_id, kind, name)` for top-level categories and `(user_id, parent_id, name)` for subcategories. Two indexes because SQLite treats NULL parent ids as all different. A default set is created at sign-up (`DEFAULT_CATEGORIES`, with buckets; Investments and EMI since ADR 0036). People who signed up earlier get Investments and EMI only when they ask for them in the plan setup (`PUT /api/categories/buckets` with `addDefaults`).

### `transactions`

| Field | Type | Notes |
|---|---|---|
| id | text PK | |
| user_id | text → user | |
| type | text: `expense`, `income`, `transfer` | |
| amount | integer | Minor units, always > 0 |
| account_id | text → accounts | Source account (money leaves it for expense and transfer) |
| to_account_id | text → accounts, nullable | Transfers only |
| category_id | text → categories, nullable | Required for expense and income, empty for transfer |
| occurred_at | integer ms | Exact moment |
| local_date | text `YYYY-MM-DD` | Day in the user's time zone when it happened |
| payee | text, nullable | Merchant or person |
| note | text, nullable | |
| source | text: `manual` for now | Later: `sms`, `notification`, `import`, `recurring` |
| created_at, updated_at, deleted_at | integer ms | |

Checks:
- `amount > 0`
- A transfer has `to_account_id` set, `to_account_id != account_id`, and no category.
- Expense and income rows have a category and no `to_account_id`.

Indexes:
- `(user_id, deleted_at, local_date, occurred_at, id)` for lists (keyset paging, newest first) and month totals
- `(user_id, account_id, local_date)` for an account's history and balance
- `(user_id, to_account_id)` for incoming transfers
- `(user_id, category_id, local_date)` for category totals and budgets
- `(user_id, updated_at)` for sync
- unique `(recurring_id, recurring_date)` where `recurring_id` is not null: one row per posted occurrence of a series

`recurring_id` and `recurring_date` (migration 0010, null for other rows) say which series and which occurrence a row was posted from (ADR 0029).

### `recurring_series`

A rule that repeats (issue #41, ADR 0029): the same shape as a transaction (`type`, `amount`, `account_id`, `to_account_id`, `category_id`, `payee`, `note`, with the same shape check) plus the schedule.

| Column | Type | Notes |
|---|---|---|
| every, unit | integer 1 to 365, `day`/`week`/`month`/`year` | Repeat every N units, counted from `start_date` (a monthly series started on the 31st lands on the last day of shorter months) |
| start_date, end_date | text YYYY-MM-DD, end nullable | Occurrence 0 is the start date |
| next_index, next_due | integer, text nullable | The next occurrence and its date; `next_due` is null once the series has ended |
| auto_post | integer bool, default 0 | The cron posts it by itself; off waits as "Due" for a tap |
| paused_at | integer ms, nullable | Paused series are not posted |
| blocked_reason | text, nullable: `account`, `category`, `failed` | Why the cron stopped posting it by itself: its account was deleted or archived, its category deleted, or 3 posts in a row failed. Cleared by an edit, a successful tap (Add), or restoring the account. Migration 0012 |
| fail_count | integer, default 0 | Posts by the cron that failed in a row; the third sets `blocked_reason = failed`. A post that lands, an edit or a tap resets it. Migration 0014 |

Indexes: `(user_id, deleted_at, next_due)`; the cron's queue, a partial index on `(next_due, id)` for auto-post, unpaused, live, unblocked series (migration 0012; read in that order, no sort).

### `budgets`

| Field | Type | Notes |
|---|---|---|
| id | text PK | |
| user_id | text → user | |
| category_id | text → categories | Expense categories only |
| month | text `YYYY-MM` | |
| amount | integer | Minor units |
| alert_percent | integer, default 80 | 1 to 100 |
| rollover | integer 0/1, default 0 | Carry last month's unspent amount forward |
| active | integer 0/1, default 1 | Off pauses the budget (no warnings, out of the month's totals). Migration 0005 |
| created_at, updated_at, deleted_at | integer ms | |

Unique: `(user_id, category_id, month)` for live rows. Checks: `amount > 0`, `month` is `YYYY-MM`.

A budget repeats until it is deleted (ADR 0035): the first read of the person's current month (their time zone; never a past or future month) when it has no row at all (live or deleted) copies the live rows of the latest earlier month that has any row, as new rows (new ids), leaving out budgets whose category is deleted or archived. Deleted rows are how a month says "no budgets": a month whose budgets were all deleted is never filled again. No schema change.

### `notifications` and `notification_settings` (ADR 0038, release 1, migration 0019)

`notifications` is the inbox. Rows are made only by the notifications cron (`modules/notifications/notifications.cron.ts`, cron `15,45 * * * *`), never by a request.

| Field | Type | Notes |
|---|---|---|
| id | text PK | UUIDv7 |
| user_id | text → user, cascade | |
| kind | text: `bill_due`, `budget_near`, `budget_over`, `review_digest`, `weekly_recap` | No CHECK, so a new kind needs no migration |
| dedupe_key | text | `bill:{seriesId}:{dueDate}:{t-1\|t0}`, `budget:{budgetId}:{month}:{near\|over}`, `review:{localDate}`, `recap:{weekStart}`. Unique per person |
| title, body | text | Plain copy, never an amount (it may reach a lock screen with push) |
| link | text | The app route a tap opens: `/recurring`, `/plan`, `/review`, `/weekly-review` |
| data | text (JSON), nullable | The facts behind it, amounts in minor units; shapes in `packages/shared/src/notifications.ts` |
| created_at | integer ms | |
| read_at | integer ms, nullable | Null while unread; a second read keeps the first time |
| deleted_at | integer ms, nullable | Soft delete. The row keeps its dedupe key, so a cleared alert is never made again |

Indexes: unique `(user_id, dedupe_key)` (the cron inserts with `INSERT OR IGNORE`, so overlapping runs make one row); `(user_id, created_at, id)` for the inbox (keyset, newest first) (the cron's prune sweeps the table by rowid, not by this index); a partial `(user_id)` where `read_at is null and deleted_at is null` for the unread check (an `exists`, never a count).

`notification_settings` is one row per person, made on their first change (no row: the defaults, in code, `updatedAt` 0). `bill_due`, `budget_near`, `budget_over`, `review_digest`, `weekly_recap` (integer bool, default 1), `quiet_start`, `quiet_end` (minutes after midnight in their time zone, default 1320 and 480; used by push in release 2, the inbox ignores them), `show_amounts` (default 0; whether a push may show amounts), `updated_at` (default 0; the base of the conflict check). A switched-off kind is not made.

**Push (release 2, migration 0020).** `notifications` gains `deliver_after` (integer, nullable: not before this Unix ms), `pushed_at` (integer, nullable) and `push_state` (text NOT NULL DEFAULT `skipped`: `pending`, `sent`, `skipped`, `failed`). Rows made before 0020, and any row an old Worker inserts without the column, are `skipped`, so they are never pushed. The create step (and an announcement's fan-out) inserts new rows with `deliver_after` = now and `push_state` `pending` only when the person has a device whose session is still valid, otherwise `skipped`, so people with no phone never use the sender's read slots; the send step moves `deliver_after` to the end of quiet hours when a row is due inside them. Partial index `notifications_push_queue_idx (deliver_after, id) WHERE push_state = 'pending'` is the sender's queue.

**Announcements (migration 0020).** `notification_settings.announcement` (integer bool, default 1): messages from the Trace team; a switch like the other kinds (`NOTIFICATION_KINDS` gains `announcement`). `announcements`: the record of each admin send. `id` (UUIDv7), `title`, `body`, `link` (nullable, one of `ANNOUNCEMENT_LINKS`), `audience` (`all` or `users`), `recipients` (rows made), `created_by` (user id, no foreign key on purpose: deleting the admin neither fails nor erases the record), `created_at`; index `(created_at, id)`. Sending is one D1 batch: `INSERT OR IGNORE INTO notifications ... SELECT` from `user` left-joined to `notification_settings` (everyone, or `u.id IN json_each(?)`, skipping a switched-off announcement), UUIDv7-shaped ids made in SQL, kind `announcement` (an urgent one has `data` `{ announcementId, urgent: true }`, read with `json_extract` by the send step to skip quiet hours), dedupe key `announcement:<id>`, `push_state` `pending`, `deliver_after` now, then the `announcements` row with `recipients = changes()`, then its `admin_audit` row (title, audience, recipients), all in the one batch. Partial index `notifications_announcement_idx (dedupe_key) WHERE kind = 'announcement'` serves the admin list's read counts. Each recipient costs about 5 written rows (the row and its 4 indexes), so a send to a thousand people is about 5,000 of D1 Free's 100,000 daily writes.

**Admin dashboard (migration 0021, additive).** `notifications.push_note` (text, nullable; `PUSH_NOTES`): why the send step holds or skipped a row, so the admin can see why a push has not gone. Pending rows: `quiet_hours` (delayed to the end of the person's quiet hours), `daily_cap` (held to the next local day with no summary to fold into), `retry` (Google or the network said try again: 429, 5xx, network error, or our own 401 / failed token exchange). Skipped rows: `summarised` (past the cap and folded into the day's "N new" summary that reached a device), `no_device` (no live endpoint, or Google said the device is gone), `stale` (older than two days, a bill past its day, or no FCM secrets and past two days). Cleared to null when the row is sent (and on `failed`, read, deleted or switched-off skips). `announcements.urgent` (integer bool NOT NULL DEFAULT 0): the send ignored quiet hours; earlier sends read as not urgent (their rows' `data` still carries it for the send step). Three indexes serve the admin reads only: `user_created_idx (created_at)` (sign-ups by day, a bounded range), `notifications_sent_idx (pushed_at) WHERE push_state = 'sent'` (pushes sent by day, and the last push as `max(pushed_at)`) and `notifications_inbox_only_idx (created_at) WHERE push_state IN ('skipped', 'failed')` (inbox-only rows by day, skipped and failed counted as in an announcement's funnel); each adds one index entry per matching row written. Old Workers ignore the new columns (the migration is ALTER and CREATE INDEX only). The admin dashboard (`GET /api/admin/dashboard`) is one D1 batch of reads over bounded windows (30 and 14 UTC days) and small tables; the queue (`GET /api/admin/notifications/queue`) reads only `pending` rows through `notifications_push_queue_idx`; an announcement's detail pages its inbox rows by rowid through `notifications_announcement_idx` (the index carries the rowid, so no sort); the send preview groups people by (time zone, quiet hours) and reads the last 36 hours of sent rows. None of them writes.

`push_endpoints`: the devices a person's alerts may go to, one per session. `id` (UUIDv7), `user_id` (FK user, cascade), `session_id` (FK session, cascade: signing out, which Better Auth does by deleting the session row, or revoking or deleting a session removes the device; an expired session row nobody touched stays until the 30-day prune), `kind` (`fcm`; `webpush` reserved), `token` (a credential: never returned or logged), `p256dh`, `auth` (nullable, web push later), `label` (nullable, 60 chars), `created_at`, `last_seen_at`, `fail_count` (kept, always 0: a device is removed only when Google says it is gone, never for rate limits, outages or our own credentials), `summary_at` (nullable: when this device last got the "N new in Trace" summary). Unique `(kind, token)`: a token registered again moves to the new person and session. Indexes on `user_id`, `session_id` and `last_seen_at` (the prune). At most 10 a person (the least recently seen goes).

`push_state`: one row (`id` = 1, checked) with `access_token` and `expires_at` (Unix ms): the cached FCM access token. A secret; never returned or logged.

Send step per run (`notifications.push.ts`): one read of up to 20 due `pending` rows with their person's zone, quiet hours, switches, devices whose session exists and has not expired (`session.expires_at`) and recent pushes; no valid device, a switched-off kind, a row already read or deleted, a row older than 2 days, or a bill whose due day passed is `skipped`; at most 4 pushes a local day, the rows past that are `skipped` only once the day's one summary reached a device (otherwise they stay pending, to go out the next day or expire); every push carries the recipient's mark (`u`); a 429 stops the run's sending; announcement rows are read after other kinds; each run also skips (bulk, up to 100) due pending rows whose person has no live device any more; then one batch writes the rows and deletes or counts failures on devices. Prune: devices with `last_seen_at` older than 30 days go in the notifications prune.

The cron judges "due" in each owner's own day and hour (`user_settings.timezone`): bills at 09:00 local or later (due tomorrow, and due today if still unpaid; auto-post series get none), budgets at any hour for people who were active in the last 6 hours (a transaction changed, or a budget of theirs was created or edited; near at the budget's own warning percent, over past 100%, the rollover counted, from `category_month_totals`), the review digest from 20:00 when payments wait in Review, the weekly recap from 09:00 on the first day of the person's week when the week just ended had transactions. At most 60 bills, 60 budgets, 40 digests and 40 recaps a run; the rest wait for the next one. A budget makes a candidate only at a level that is switched on and not yet made, so a switched-off level never uses up the slots. Bills, the digest and the recap only look at zones whose local hour is inside their window (the dedupe key still guards a repeat); each kind looks at no more than 40 zones a run, in turns (the start moves by 40 every 30 minutes, so with Z zones each is served within ceil(Z/40)+1 runs). Each kind is read and written on its own: one that fails is logged (`notifications.kind_failed`) and the others still run. A bill's title uses the payee or note with digit runs of three or more and currency symbols removed (`safeBillName`), falling back to the category or account name, so no amount reaches a title.

Prune: each run deletes from one window of 400 rows of the table (by rowid, which grows with time; the window moves every run, so the whole table is swept in turns whether or not a person got a new row): read or deleted rows older than 90 days and unread rows older than 180 days. Measured (`notifications.scale.d1.test.ts`, 50 people in 4 zones, 10 budgets, 5 bills each): a steady run is 6 D1 queries (zones, four reads that find nothing new, one prune window) and about 1,130 rows read (about 22 per person); the first run with everything due is 11 queries and about 2,630 rows read.

### `idempotency_keys` (ADR 0032 amendment 2026-12-21, migration 0022)

Answers to writes sent with an `Idempotency-Key` header, only on routes of kind `idempotency-key` in `write-safety.ts` (today the admin announcement send); every other route is safe by design and never touches this table. Kept 24 hours so a retry gets the first 2xx answer without running again. Per person.

| Column | Type | Notes |
|---|---|---|
| user_id | text → user, `ON DELETE CASCADE` | Part of the primary key |
| key | text | The client's key, 1 to 255 visible characters; primary key with `user_id` |
| method, path | text | Of the first request; the same key for anything else is 422 |
| request_hash | text | SHA-256 hex over method, path and query, canonical JSON body (keys sorted), `X-Base-Updated-At`, `X-Occurrence` |
| status | integer, null | Null while the first try runs (a claim); the HTTP status once answered |
| response_body | text, null | The JSON answer, at most 64 KB (empty for 204) |
| created_at | integer | Unix ms; indexed; the half-hourly cron deletes rows older than 24 hours, 500 a run |

A new key is claimed with `INSERT ... ON CONFLICT DO NOTHING` and filled in after the handler runs. Only a 2xx is stored; any other answer, and one over 64 KB, deletes the claim. A claim with no answer after 15 s may be taken over; a running one answers 503 `IDEMPOTENCY_IN_PROGRESS`.

### `app_config` (app controls, ADR 0020)

Global settings an admin changes from the web app's Settings. The one table without `user_id`: it belongs to the app, not a user. A row exists only for a control that was changed; missing controls use the defaults in `@trace/shared` `APP_CONTROLS`.

| Column | Type | Notes |
|---|---|---|
| key | text PK | A key of `APP_CONTROLS` (`auth_look`, `screenshots_allowed`) |
| value | text | JSON; validated against the control's schema on write and on read |
| updated_at | integer | Unix ms |
| updated_by | text → user, `ON DELETE SET NULL` | The admin who changed it |

### `admin_audit` (ADR 0021)

The permanent admin activity log. No emails or IP addresses.

| Column | Type | Notes |
|---|---|---|
| id | text PK | UUIDv7 |
| actor_id | text → user, `ON DELETE SET NULL` | Who |
| action | text | `config.change`, `users.view` (older rows: `step_up.success`, `step_up.failure`) |
| target | text | The control key, when there is one |
| before, after | text | JSON values |
| request_id | text | Ties the row to Workers Logs |
| created_at | integer | Unix ms; indexed, and with actor_id for the write limit |

## Old collections not carried into Phase 1

See [features.md](features.md) for the phase each one belongs to. In short:
- **Replaced:** `users`, `userSession` by Better Auth. `idempotency_records` by client-made ids (the same id twice is the same row).
- **Dropped:** `api_keys`, `ledger_blocks`, `ledger_backfills`, `log_security`, `log_unlock_sessions`, `security_rate_limits`, `import_locks`.
- **Later phases:** everything else (captures, credit statements, goals, loans, holdings and so on).

## Open issues

1. **Sync cursor.** Pulling changes by `updated_at` alone can miss rows written in the same millisecond. Decide before mobile sync (Phase 2): either `(updated_at, id)` as the cursor, or a per-user change counter.

### `captures` (ADR 0025)

A captured bank message's parsed fields; never the raw text, which stays on the phone. Unique `(user_id, content_hash)` drops duplicates. `status`: `pending` (waiting in Review, with a `reason`), `resolved` (a transaction exists: `transaction_id`), `discarded`. Columns: channel, sender, package_name, content_hash, received_at, local_date, parser_id, parser_version, confidence, type, amount (minor units), currency, last4, instrument, merchant, ref, bank_name, balance, reason, account_id (matched by digits), transaction_id, status, created_at, updated_at. Index `(user_id, status, received_at)`. A re-read (ADR 0027 amendment) may replace the parsed columns of a `pending` row with a newer parser's better read (`parser_version` then holds that version) and resolve it.

### `capture_formats` (ADR 0030)

What the parsers could not read: an anonymised template of each message shape that went to Review, counted. **No `user_id`, on purpose**: it cannot be traced to a person and survives account deletion. `id` is the SHA-256 hex of `sender|format` (primary key). Columns: sender (bank sender id or app package), channel, parser_id, parser_version, reason, format (masked: words kept, digits as 9, amounts as `{amt}`, 400 characters at most), count, first_seen_at, last_seen_at. No index on `count` (dropped in migration 0012: the read below sorts 5000 rows at most). Stops taking new formats at 5000 rows, checked with `max(rowid)` (one row read). Only messages no parser read (`parse.kind` `unknown`) add a format. Migration 0011. Read: `select reason,sender,format,count from capture_formats order by count desc limit 50`.

### Deleting an account (ADR 0031)

`delete from user where id = ?` removes the person's rows from every table with a `user_id` (all cascade). `admin_audit.actor_id` and `app_config.updated_by` are set to null; `capture_formats` has no user link and stays.

### `category_rules`

"Always do this for {merchant}": `match` (lower-case merchant text) → `category_id`, unique per user. A captured payment whose merchant contains `match` gets that category.

### Review columns on `transactions`

`source` is `manual`, `sms` or `notification`. `review_status` is `unreviewed` for captured rows until confirmed (`confirmed`), null for manual rows; partial index `(user_id, review_status)`. `capture_id` points at the capture. Migration 0006.
