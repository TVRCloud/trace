# Trace

Personal finance app: every rupee leaves a trace, and the app follows it. Track accounts, transactions and budgets on the web and on Android, with bank SMS capture on the phone.

Trace is a faster, leaner rebuild of an earlier expense tracker. "Trace" is a working name.

## Status

Starter scaffold only. Phase 1 (core money) is being designed. See the [feature tracker](docs/features.md).

## Stack

| Part | Tech |
|---|---|
| API | Hono on Cloudflare Workers, D1, Drizzle ORM, Better Auth, Zod and OpenAPI |
| Web | React, Vite, Tailwind, shadcn/ui, TanStack Query, Recharts. Served by the same Worker as the API |
| Mobile | Expo SDK 58 (Android dev build), Expo Router, expo-sqlite |
| Tooling | npm workspaces, TypeScript, Vitest, oxlint, ESLint, GitHub Actions |

## Repo layout

```
apps/
  api/          Hono API on Cloudflare Workers
  web/          React web app
  mobile/       Expo Android app
packages/
  shared/       Zod schemas, money and id helpers used everywhere
  db/           Drizzle database schema
  api-client/   Typed client for the API
  sms-parser/   Bank SMS parser (Phase 2)
  config/       Shared TypeScript settings
docs/           Architecture, database, features, decisions
```

## Getting started

Needs Node 24 (see `.nvmrc`). For the mobile app you also need Android Studio and an Android device or emulator.

```sh
npm install

# API (Worker) on http://localhost:8787, with a local D1 copy
# Needs apps/api/.env.keys (the dotenvx private key) from the owner. See docs/environment.md
npm run db:migrate:local -w @trace/api
npm run dev:api

# Web on http://localhost:5173 (open this one; it forwards /api to the Worker)
npm run dev:web

# Mobile: build and install the dev client once, then start Metro
npm run android -w @trace/mobile
npm run dev:mobile
```

## Scripts (from the repo root)

| Command | What it does |
|---|---|
| `npm run lint` | oxlint, then ESLint |
| `npm run typecheck` | TypeScript in every workspace |
| `npm test` | Vitest across packages and apps |
| `npm run build` | Build every workspace that has a build |
| `npm run check:env` | Fail if a committed `.env` file has a plaintext value |

## Deploy

Live at https://trace.trace-money.workers.dev. One environment, production. Merging a ship PR into `main` runs CI, then the Deploy workflow: D1 bookmark, migrations, web build, and `wrangler deploy` with secrets. See [ADR 0010](docs/adr/0010-single-worker-single-environment.md) and [environment.md](docs/environment.md#github-settings-for-deploys).

## Docs

- [Performance](docs/performance.md): speed budgets and rules, read first
- [Architecture](docs/architecture.md)
- [Database](docs/database.md)
- [Feature tracker](docs/features.md)
- [Environment and secrets](docs/environment.md)
- [Conventions](docs/conventions.md): git workflow, code, database changes
- [Decision records](docs/adr/)
