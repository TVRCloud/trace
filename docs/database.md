# Database

Status: **Phase 1 tables approved (2026-11-28) and in the schema.** Source: `packages/db/src/schema/` (`auth.ts` for Better Auth, `app.ts` for app tables). Migration: `apps/api/drizzle/0000_init.sql`.

The server database is Cloudflare D1 (SQLite). The phone keeps a copy of the user's rows in expo-sqlite with the same table shapes, so the schema lives once in `packages/db` and both apps import it.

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

### Auth tables (Better Auth)

Owned by Better Auth. We don't add product fields to them; user preferences live in `user_settings`.

| Table | Fields |
|---|---|
| `user` | id, name, email (unique), email_verified, image, role (`user` or `admin`, default `user`; set only with `pnpm --filter @trace/api admin:grant`, ADR 0020), created_at, updated_at |
| `session` | id, user_id, token (unique), expires_at, ip_address, user_agent, created_at, updated_at |
| `account` | id, user_id, account_id, provider_id, password (hash), access_token, refresh_token, id_token, access_token_expires_at, refresh_token_expires_at, scope, created_at, updated_at |
| `verification` | id, identifier, value, expires_at, created_at, updated_at (email verification and password reset) |
| `rate_limit` | id, key, count, last_request. Keeps login rate limits in D1 so they hold across Worker isolates |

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

Unique names among live rows: `(user_id, kind, name)` for top-level categories and `(user_id, parent_id, name)` for subcategories. Two indexes because SQLite treats NULL parent ids as all different. A default set is created at sign-up (Phase 1 feature work).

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
| created_at, updated_at, deleted_at | integer ms | |

Unique: `(user_id, category_id, month)` for live rows. Checks: `amount > 0`, `month` is `YYYY-MM`.

### `app_config` (app controls, ADR 0020)

Global settings an admin changes from the web app's Settings. The one table without `user_id`: it belongs to the app, not a user. A row exists only for a control that was changed; missing controls use the defaults in `@trace/shared` `APP_CONTROLS`.

| Column | Type | Notes |
|---|---|---|
| key | text PK | A key of `APP_CONTROLS` (`auth_look`, `screenshots_allowed`) |
| value | text | JSON; validated against the control's schema on write and on read |
| updated_at | integer | Unix ms |
| updated_by | text → user, `ON DELETE SET NULL` | The admin who changed it |

### `admin_step_up` (ADR 0021)

An admin's password confirmation, one row per session, valid 10 minutes.

| Column | Type | Notes |
|---|---|---|
| session_id | text PK → session, `ON DELETE CASCADE` | |
| verified_at | integer | Unix ms |

### `admin_audit` (ADR 0021)

The permanent admin activity log. No emails or IP addresses.

| Column | Type | Notes |
|---|---|---|
| id | text PK | UUIDv7 |
| actor_id | text → user, `ON DELETE SET NULL` | Who |
| action | text | `config.change`, `step_up.success`, `step_up.failure` |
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
