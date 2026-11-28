# Database

Status: **Phase 1 tables proposed, waiting for owner sign-off.** Nothing below exists in `apps/api/src/db/schema.ts` yet except the Better Auth tables.

The server database is Cloudflare D1 (SQLite). The phone keeps a copy of the user's rows in expo-sqlite with the same table shapes, so the schema is written once in Drizzle and shared.

## Rules for every table

These come from the ADRs in [adr/](adr/). Each table follows them unless it says otherwise.

| Rule | What it means | Why | ADR |
|---|---|---|---|
| UUIDv7 text ids | `id TEXT PRIMARY KEY`, created on the device or server | Phone can create rows offline with no clash; time-ordered so inserts stay fast | [0002](adr/0002-uuidv7-ids.md) |
| Money as integer minor units | `INTEGER`, paise for INR. Never `REAL` | No float rounding errors | [0003](adr/0003-money-integer-minor-units.md) |
| Timestamps as integer ms | `created_at`, `updated_at`: Unix ms, UTC | Cheap to compare and index, same on phone and server | [0004](adr/0004-sync-columns-and-soft-delete.md) |
| Soft delete | `deleted_at INTEGER NULL`. A delete sets it; rows are never removed by the app | The phone must learn about deletes during sync | [0004](adr/0004-sync-columns-and-soft-delete.md) |
| Owned by a user | `user_id TEXT NOT NULL` → `user.id`, `ON DELETE CASCADE` | Every query is scoped by user; deleting an account removes its data | |
| Indexes start with `user_id` | Composite indexes lead with `user_id` | All reads are per user | |
| snake_case columns | Drizzle maps them to camelCase in TypeScript | SQL convention | |
| Calendar days as text | `YYYY-MM-DD`, in the user's time zone | A day doesn't move when the user travels; month and day grouping is a plain index range | [0005](adr/0005-derived-balances-and-local-date.md) |

## Phase 1 tables

### Auth tables (Better Auth, already in the schema)

Owned by Better Auth. We don't add product fields to them; user preferences live in `user_settings`.

| Table | Fields |
|---|---|
| `user` | id, name, email (unique), email_verified, image, created_at, updated_at |
| `session` | id, user_id, token (unique), expires_at, ip_address, user_agent, created_at, updated_at |
| `account` | id, user_id, account_id, provider_id, password (hash), access_token, refresh_token, id_token, access_token_expires_at, refresh_token_expires_at, scope, created_at, updated_at |
| `verification` | id, identifier, value, expires_at, created_at, updated_at (email verification and password reset) |
| `rate_limit` | id, key, count, last_request. **New:** needed so login rate limits survive across Worker isolates ([open issue](#open-issues)) |

Sign-up works the same from web and mobile: both call Better Auth's email and password endpoints. The mobile app uses the `@better-auth/expo` plugin and keeps the session in expo-secure-store.

### `user_settings` (one row per user)

| Field | Type | Notes |
|---|---|---|
| user_id | text PK → user | |
| base_currency | text, default `INR` | ISO 4217 code. Locked once money data exists (rule carried from old app) |
| timezone | text, default `Asia/Kolkata` | IANA zone; decides `local_date` and where a day starts |
| week_starts_on | integer, default `1` | 0 Sunday to 6 Saturday |
| updated_at | integer ms | |

Theme, language and other display choices stay on the device, not in the database.

### `accounts`

| Field | Type | Notes |
|---|---|---|
| id | text PK | UUIDv7 |
| user_id | text → user | |
| name | text | |
| type | text: `cash`, `bank`, `credit_card`, `wallet` | Old `savings` is a bank account; old `investment` moves to holdings (later phase) |
| opening_balance | integer | Minor units. Balance shown = opening balance + transactions ([0005](adr/0005-derived-balances-and-local-date.md)) |
| color | text, nullable | |
| icon | text, nullable | |
| sort_order | integer, default 0 | |
| archived_at | integer ms, nullable | Hidden from pickers, kept in history |
| created_at, updated_at, deleted_at | integer ms | |

Index: `(user_id, deleted_at, sort_order)`.

Credit card details (limit, statement day, due day) come in Phase 3 as their own table.

### `categories`

**New compared with the old app.** The old app stored category names as free text on each row. That led to alias tables to fix spellings, and a rename meant rewriting every row.

| Field | Type | Notes |
|---|---|---|
| id | text PK | |
| user_id | text → user | |
| kind | text: `expense`, `income` | |
| name | text | |
| parent_id | text → categories, nullable | One level of subcategory |
| icon | text, nullable | |
| color | text, nullable | |
| sort_order | integer, default 0 | |
| archived_at | integer ms, nullable | |
| created_at, updated_at, deleted_at | integer ms | |

Unique: `(user_id, kind, parent_id, name)` for live rows. A default set is created at sign-up.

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
- `(user_id, deleted_at, local_date)` for lists and month totals
- `(user_id, account_id, local_date)` for an account's history and balance
- `(user_id, to_account_id)` for incoming transfers
- `(user_id, category_id, local_date)` for category totals and budgets
- `(user_id, updated_at)` for sync

### `budgets`

| Field | Type | Notes |
|---|---|---|
| id | text PK | |
| user_id | text → user | |
| category_id | text → categories | Expense categories only |
| month | text `YYYY-MM` | |
| amount | integer | Minor units |
| alert_percent | integer, default 80 | |
| rollover | integer 0/1, default 0 | Carry last month's unspent amount forward |
| created_at, updated_at, deleted_at | integer ms | |

Unique: `(user_id, category_id, month)` for live rows.

## Old collections not carried into Phase 1

See [features.md](features.md) for the phase each one belongs to. In short:
- **Replaced:** `users`, `userSession` by Better Auth. `idempotency_records` by client-made ids (the same id twice is the same row).
- **Dropped:** `api_keys`, `ledger_blocks`, `ledger_backfills`, `log_security`, `log_unlock_sessions`, `security_rate_limits`, `import_locks`.
- **Later phases:** everything else (captures, credit statements, goals, loans, holdings and so on).

## Open issues

1. **Login rate limit.** Better Auth's default rate limit is kept in memory, and the API creates the auth object on every request, so the limit never builds up. Fix in Phase 1: `rateLimit: { storage: "database" }` with the `rate_limit` table, and read the client IP from `cf-connecting-ip`.
2. **Sync cursor.** Pulling changes by `updated_at` alone can miss rows written in the same millisecond. Decide before mobile sync (Phase 2): either `(updated_at, id)` as the cursor, or a per-user change counter.
