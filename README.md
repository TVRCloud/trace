# Trace

Personal finance app: every rupee leaves a trace, and the app follows it. Track accounts, transactions and budgets on the web and on Android, with bank SMS capture on the phone.

Trace is a faster, leaner rebuild of an earlier expense tracker. "Trace" is a working name.

## Status

Starter scaffold only. Phase 1 (core money) is being designed. See the [feature tracker](docs/features.md).

## Stack

| Part | Tech |
|---|---|
| API | Hono on Cloudflare Workers, D1, Drizzle ORM, Better Auth, Zod and OpenAPI |
| Web | React, Vite, Tailwind, shadcn/ui, TanStack Query, Recharts. Served by the `app` Worker |
| Mobile | Expo SDK 58 (Android dev build), Expo Router, expo-sqlite |
| Tooling | pnpm workspaces, Turborepo, TypeScript, Vitest, oxlint, ESLint, GitHub Actions |

## Repo layout

```
apps/
  api/          Worker `api`: Hono API on Cloudflare Workers
  web/          Worker `app`: React web app
  mobile/       Expo Android app
packages/
  shared/       Zod schemas, money and id helpers used everywhere
  db/           Drizzle database schema
  api-client/   Typed client for the API
  sms-parser/   Bank SMS parser (Phase 2)
  config/       Shared TypeScript settings
docs/           Architecture, database, features, decisions
```

Folder rules and where new code goes: [docs/guidelines/structure.md](docs/guidelines/structure.md).

## Getting started

Needs Node 24 (see `.nvmrc`) and pnpm: run `corepack enable pnpm` once (the version comes from `packageManager` in `package.json`). For the mobile app you also need Android Studio and an Android device or emulator.

```sh
pnpm install

# API + web together, in one terminal (Turborepo's split view).
# Applies local database migrations first, then starts:
#   API (Worker) on http://localhost:8787, with a local D1 copy
#   Web on http://localhost:5173 (open this one; it forwards /api to the API)
# Needs apps/api/.env.keys (the dotenvx private key) from the owner. See docs/environment.md
pnpm dev

# API + web + mobile (Expo). Build and install the dev client once first:
pnpm --filter @trace/mobile android
pnpm dev:all
```

**Mobile without a build (Expo Go):** install **Expo Go** on the phone (Play Store), then `pnpm dev:go` and scan the QR code. Set `EXPO_PUBLIC_API_URL` in `apps/mobile/.env` to your Mac's network IP (e.g. `http://192.168.1.5:8787`) and start the API reachable from the phone: `pnpm --filter @trace/api dev --ip 0.0.0.0`. In Expo Go the native splash and app icon are Expo's; everything else is the real app.

In the split view: arrow keys (or j/k) pick a service, `i` types into it (e.g. Expo's `a` and `r` keys), `Ctrl+z` stops typing, `Ctrl+c` stops everything. One service alone: `pnpm dev:api`, `pnpm dev:web` or `pnpm dev:mobile`.

## Scripts (from the repo root)

| Command | What it does |
|---|---|
| `pnpm dev` | API + web in one terminal (migrates the local database first) |
| `pnpm dev:all` | API + web + mobile |
| `pnpm lint` | oxlint, then ESLint |
| `pnpm typecheck` | TypeScript in every workspace (Turborepo, cached) |
| `pnpm test` | Vitest across packages and apps |
| `pnpm build` | Build every workspace that has a build (Turborepo, cached) |
| `pnpm check` | Everything CI runs: env check, lint, typecheck, tests |
| `pnpm check:env` | Fail if a committed `.env` file has a plaintext value |

## Deploy

Live at https://app.trace-money.workers.dev (API: https://api.trace-money.workers.dev). One environment, production, on two Workers: `app` (web) and `api` (backend), joined by a service binding. Merging a ship PR into `main` runs CI, then the Deploy workflow: D1 bookmark, migrations, `api` deploy with secrets, then the `app` build and deploy. See [ADR 0011](docs/adr/0011-separate-app-and-api-workers.md) and [environment.md](docs/environment.md#github-settings-for-deploys).

## Docs

- [Performance](docs/performance.md): speed budgets and rules, read first
- [Architecture](docs/architecture.md)
- [Database](docs/database.md)
- [Feature tracker](docs/features.md)
- [Environment and secrets](docs/environment.md)
- [Conventions](docs/conventions.md): git workflow, code, database changes
- [Bruno collection](bruno/README.md): every API endpoint, ready to send and test
- [Guidelines](docs/guidelines/README.md): [design](docs/guidelines/design.md), [structure](docs/guidelines/structure.md) and [coding](docs/guidelines/coding.md) rules every change follows
- [Decision records](docs/adr/)
