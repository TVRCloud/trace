# Architecture

Trace rebuilds the old `expense-tracker` (Next.js, MongoDB) and `expense-tracker-mobile` (Flutter). The main goals are speed and a smaller, cleaner feature set. The old repos are the reference for behaviour, not for structure.

## Shape

```
Browser ──▶ app.trace-money.workers.dev  (Worker "app": static web build)
               └─ /api/* ──service binding──▶ Worker "api" ─▶ D1
Android app ──▶ api.trace-money.workers.dev/api/* ──▶ ┘        Cron Trigger, R2
   └─ local cache ◀── batched sync (Phase 2)
```

Two Workers ([ADR 0011](adr/0011-separate-app-and-api-workers.md)): `app` serves the web app and forwards `/api` to `api` over a service binding, so the browser sees one origin; `api` holds the API, secrets and database. One environment, production, deployed from `main` ([ADR 0010](adr/0010-single-worker-single-environment.md)). Local dev uses a local D1 copy.

## Workspaces

| Path | What | Key tech |
|---|---|---|
| `apps/api` | Worker `api`: HTTP API under `/api`, auth, scheduled jobs | Hono, @hono/zod-openapi, Better Auth, Drizzle, D1, Wrangler |
| `apps/web` | Worker `app`: web app, plus `/api` forwarding to `api` | React, Vite, Tailwind, shadcn/ui, TanStack Query, Recharts |
| `apps/mobile` | Android app | Flutter (ADR 0026): Riverpod, go_router, Dio, native Kotlin capture |
| `packages/shared` | Code used by all apps: Zod schemas, money helpers, budget math | Zod |
| `packages/db` | Drizzle schema for D1 and the phone's SQLite copy | Drizzle |
| `packages/api-client` | Typed client for the API, built from the API's own route types | Hono client |
| `packages/sms-parser` | Indian bank and UPI SMS parser (Phase 2) | |
| `packages/config` | Shared TypeScript settings | |

Folder layout and import rules: [structure.md](guidelines/structure.md). Internal packages export TypeScript source directly. `packages/db` holds the Drizzle schema shared by the API and (later) the mobile app. There's no build step between packages; each app's bundler compiles them.

## Decisions

Recorded as ADRs in [adr/](adr/). Summary:

| # | Decision |
|---|---|
| [0001](adr/0001-stack-and-monorepo.md) | Monorepo on Cloudflare (Workers, D1, R2) |
| [0013](adr/0013-pnpm-turborepo-feature-folders.md) | pnpm + Turborepo; feature folders in every app |
| [0002](adr/0002-uuidv7-ids.md) | UUIDv7 text ids everywhere |
| [0003](adr/0003-money-integer-minor-units.md) | Money as integer minor units |
| [0004](adr/0004-sync-columns-and-soft-delete.md) | `created_at`, `updated_at`, `deleted_at` on every synced table; soft delete |
| [0005](adr/0005-derived-balances-and-local-date.md) | Account balances derived from transactions; `local_date` stored on each transaction |
| [0006](adr/0006-categories-table.md) | Categories as a table, not free text |
| [0007](adr/0007-web-spa-cache-first.md) | Web app as a cache-first SPA |
| [0009](adr/0009-password-hashing-free-tier.md) | PBKDF2 password hashing sized for the Workers Free plan |
| [0010](adr/0010-single-worker-single-environment.md) | One environment (production), one database |
| [0011](adr/0011-separate-app-and-api-workers.md) | Separate `app` and `api` Workers joined by a service binding |
| [0012](adr/0012-batched-capture-sync.md) | Batched capture and sync for mobile (Phase 2, proposed) |

## Why it should be faster than the old app

Full rules and budgets: [performance.md](performance.md).

- The API runs on Workers next to the user, with no cold Node server and no Mongo connection setup per request.
- Every query is scoped by user and served from an index that starts with `user_id` ([database.md](database.md)).
- Month, day and category totals read `local_date` ranges from an index; no time-zone maths in queries.
- Mobile reads from the local SQLite copy first, so screens don't wait on the network.
- Fewer moving parts: no Redis, no SSE stream, no custom Node server.

## Auth

Better Auth with email and password, mounted at `/api/auth`. The same endpoints serve web (cookie session, same origin, so no CORS) and mobile (the Flutter app reads the session cookie from `Set-Cookie`, keeps it in encrypted native storage and sends it as a `Cookie` header with `expo-origin: trace://`, ADR 0026). Sign-up works from either app. Passwords: 10 to 128 characters, hashed with PBKDF2-SHA256 sized for the Workers Free CPU limit ([ADR 0009](adr/0009-password-hashing-free-tier.md)).

D1 bindings exist only inside a request, so the auth object is built per request from `c.env`. Because of that, the login rate limit is stored in D1, not in memory.

## Offline sync

Design before any mobile screens. Direction so far (from research, to confirm in an ADR during Phase 2):
- The phone writes to SQLite first and records each change in an outbox table.
- Sync pushes the outbox, then pulls server changes since a cursor.
- Conflicts: last write wins per row by `updated_at`. A delete (`deleted_at`) wins over a later edit.
- Ids are made on the phone (UUIDv7), so pushing the same change twice is harmless.
- Captured SMS are parsed on the phone and synced in batches, never one call per message ([ADR 0012](adr/0012-batched-capture-sync.md)).
- The Kotlin capture module (`apps/mobile/android/.../capture`) keeps an encrypted outbox and uploads up to 50 parsed items per `POST /api/captures/sync`, authenticated with the stored session cookie (`Cookie`, `expo-origin: trace://`, `x-trace-client`). A 401 stops uploads and flags reconnect with the outbox kept. Raw message text never leaves the phone. Until the TypeScript parser is ported, the phone sends a cheap amount/direction/last-four parse at low confidence, so every capture waits in Review.

Sources: [Expo: build offline-first apps](https://expo.dev/blog/build-offline-first-mobile-apps), [Turso: local-first sync guide](https://turso.tech/blog/building-local-first-apps-the-complete-guide-to-offline-first-database-sync), [conflict-safe SQLite sync in React Native](https://dev.to/sathish_daggula/react-native-offline-first-conflict-safe-sqlite-sync-549a).

## Scheduled jobs

One Cron Trigger every 30 minutes calls the Worker's `scheduled` handler, which runs the jobs that are due. That covers jobs like "21:00 in the user's time zone" without one cron per time zone.

## Known risks and gaps

1. **Email:** nodemailer doesn't run on Workers. Password reset and verification send through Gmail SMTP over Workers TCP sockets (worker-mailer, ADR 0034), behind one `sendMail` so an HTTP provider can replace it later.
2. **Web push:** the `web-push` package needs Node crypto. Use a WebCrypto-based library.
3. **CPU limits:** the Workers Free plan allows 10 ms CPU per request. Password hashing is sized for it ([ADR 0009](adr/0009-password-hashing-free-tier.md)); measure every heavy endpoint against it.
4. **Receipts:** need an R2 bucket of their own.
5. **Capture module:** the Kotlin module needs `NotificationListenerService` as well as the SMS receiver.
6. **Mobile extras:** home widgets, QR scan, voice entry and APK self-update aren't covered yet.
7. **Offline sync** is the hardest part. See above.
8. **Data migration:** a one-time script from MongoDB to D1. Old money is already integer minor units; free-text categories map to category rows.
