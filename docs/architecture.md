# Architecture

Trace rebuilds the old `expense-tracker` (Next.js, MongoDB) and `expense-tracker-mobile` (Flutter). The main goals are speed and a smaller, cleaner feature set. The old repos are the reference for behaviour, not for structure.

## Shape

```
apps/web (React + Vite, Cloudflare Pages)  ─┐
                                           ├─ HTTPS, typed Hono client ─▶ apps/api (Hono on Cloudflare Workers) ─▶ D1
apps/mobile (Expo, Android)  ──────────────┘                                │
   └─ expo-sqlite (offline copy) ◀── sync ──────────────────────────────────┘  Cron Triggers, R2
```

## Workspaces

| Path | What | Key tech |
|---|---|---|
| `apps/api` | HTTP API, auth, scheduled jobs | Hono, @hono/zod-openapi, Better Auth, Drizzle, D1, Wrangler |
| `apps/web` | Web app | React, Vite, Tailwind, shadcn/ui, TanStack Query, Recharts |
| `apps/mobile` | Android app | Expo SDK 58 dev build, Expo Router, expo-sqlite, Drizzle, TanStack Query |
| `packages/shared` | Code used by all apps: Zod schemas, money helpers, budget math | Zod |
| `packages/db` | Drizzle schema for D1 and the phone's SQLite copy | Drizzle |
| `packages/api-client` | Typed client for the API, built from the API's own route types | Hono client |
| `packages/sms-parser` | Indian bank and UPI SMS parser (Phase 2) | |
| `packages/config` | Shared TypeScript settings | |

Internal packages export TypeScript source directly. `packages/db` holds the Drizzle schema shared by the API and (later) the mobile app. There's no build step between packages; each app's bundler compiles them.

## Decisions

Recorded as ADRs in [adr/](adr/). Summary:

| # | Decision |
|---|---|
| [0001](adr/0001-stack-and-monorepo.md) | npm workspaces monorepo on Cloudflare (Workers, D1, Pages, R2) |
| [0002](adr/0002-uuidv7-ids.md) | UUIDv7 text ids everywhere |
| [0003](adr/0003-money-integer-minor-units.md) | Money as integer minor units |
| [0004](adr/0004-sync-columns-and-soft-delete.md) | `created_at`, `updated_at`, `deleted_at` on every synced table; soft delete |
| [0005](adr/0005-derived-balances-and-local-date.md) | Account balances derived from transactions; `local_date` stored on each transaction |
| [0006](adr/0006-categories-table.md) | Categories as a table, not free text |
| [0007](adr/0007-web-spa-cache-first.md) | Web app as a cache-first SPA |

## Why it should be faster than the old app

Full rules and budgets: [performance.md](performance.md).

- The API runs on Workers next to the user, with no cold Node server and no Mongo connection setup per request.
- Every query is scoped by user and served from an index that starts with `user_id` ([database.md](database.md)).
- Month, day and category totals read `local_date` ranges from an index; no time-zone maths in queries.
- Mobile reads from the local SQLite copy first, so screens don't wait on the network.
- Fewer moving parts: no Redis, no SSE stream, no custom Node server.

## Auth

Better Auth with email and password. The same endpoints serve web (cookie session) and mobile (`@better-auth/expo`, token kept in expo-secure-store). Sign-up works from either app.

D1 bindings exist only inside a request, so the auth object is built per request from `c.env`. Because of that, the rate limit must be stored in the database, not in memory ([database.md open issues](database.md#open-issues)).

## Offline sync

Design before any mobile screens. Direction so far (from research, to confirm in an ADR during Phase 2):
- The phone writes to SQLite first and records each change in an outbox table.
- Sync pushes the outbox, then pulls server changes since a cursor.
- Conflicts: last write wins per row by `updated_at`. A delete (`deleted_at`) wins over a later edit.
- Ids are made on the phone (UUIDv7), so pushing the same change twice is harmless.

Sources: [Expo: build offline-first apps](https://expo.dev/blog/build-offline-first-mobile-apps), [Turso: local-first sync guide](https://turso.tech/blog/building-local-first-apps-the-complete-guide-to-offline-first-database-sync), [conflict-safe SQLite sync in React Native](https://dev.to/sathish_daggula/react-native-offline-first-conflict-safe-sqlite-sync-549a).

## Scheduled jobs

One Cron Trigger every 30 minutes calls the Worker's `scheduled` handler, which runs the jobs that are due. That covers jobs like "21:00 in the user's time zone" without one cron per time zone.

## Known risks and gaps

1. **Email:** nodemailer doesn't run on Workers. Password reset needs Cloudflare Email or Resend.
2. **Web push:** the `web-push` package needs Node crypto. Use a WebCrypto-based library.
3. **CPU limits:** the Workers free plan allows 10 ms CPU per request, and password hashing can go over that. Plan for the paid plan.
4. **Receipts:** need an R2 bucket of their own.
5. **Capture module:** the Kotlin module needs `NotificationListenerService` as well as the SMS receiver.
6. **Mobile extras:** home widgets, QR scan, voice entry and APK self-update aren't covered yet.
7. **Offline sync** is the hardest part. See above.
8. **Data migration:** a one-time script from MongoDB to D1. Old money is already integer minor units; free-text categories map to category rows.
