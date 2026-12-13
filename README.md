# Trace

Personal finance for India: every rupee leaves a trace, and the app follows it. Track accounts, transactions and budgets on the web and on Android. The Android app reads your bank SMS on the phone, so payments appear without typing them in. The text of your messages never leaves the phone.

Live: https://app.trace-money.workers.dev · API: https://api.trace-money.workers.dev · Latest Android build: [GitHub releases](https://github.com/TVRCloud/trace/releases/latest)

Trace is a faster, leaner rebuild of an earlier expense tracker. "Trace" is a working name.

## What works today

| Area | State |
|---|---|
| Accounts (bank, cash, wallet, savings, investment, credit card), transactions, categories, budgets, Overview | Web and Android |
| Bank SMS and bank-app notification capture, on-device parser, Review inbox | Android. Confident payments are created by themselves; the rest wait in Review with the original message shown on the phone |
| Sign-up and sign-in (email and password), in-app updates, admin area (web only) | Live |
| Bills and recurring | Web and Android |
| Not built yet: goals, loans, investments, analytics, import and export, push alerts | See [the feature tracker](docs/features.md) |

The full state, open items and how the owner works are in [docs/progress.md](docs/progress.md). Read it first when continuing the work.

## Stack

| Part | Tech |
|---|---|
| API | Hono on Cloudflare Workers, D1, Drizzle ORM, Better Auth, Zod and OpenAPI |
| Web | React, Vite, Tailwind, shadcn/ui, TanStack Query and Router. Served by the `app` Worker |
| Android | Flutter (Riverpod, go_router, Dio) with native Kotlin for capture and upload, joined by Pigeon |
| Parser | `packages/sms-parser` (TypeScript) and `packages/sms-parser-kotlin` (the same rules for the phone, checked against 2,800+ golden cases) |
| Tooling | pnpm workspaces, Turborepo, TypeScript, Vitest, oxlint, ESLint, GitHub Actions, Sentry, dotenvx |

## Repo layout

```
apps/
  api/            Worker `api`: Hono API (D1, Drizzle, Better Auth)
  web/            Worker `app`: React web app
  mobile/         Flutter Android app (Kotlin capture module in android/)
packages/
  shared/         Zod schemas, money, id and date helpers used everywhere
  db/             Drizzle database schema
  api-client/     Typed client for the API
  ui-tokens/      Design tokens, generated into CSS for the web
  sms-parser/     Bank SMS parser (TypeScript)
  sms-parser-kotlin/  The same parser for the phone (JVM Kotlin)
  config/         Shared TypeScript settings
bruno/            One request per API endpoint, ready to send and test
docs/             Architecture, database, features, guidelines, decision records
scripts/          Repo tooling
```

Folder rules and where new code goes: [docs/guidelines/structure.md](docs/guidelines/structure.md).

## Getting started

Needs Node 24 (see `.nvmrc`) and pnpm: run `corepack enable pnpm` once (the version comes from `packageManager` in `package.json`). The encrypted env files need the dotenvx private key (`apps/api/.env.keys`) from the owner: see [docs/environment.md](docs/environment.md). The Android app also needs Flutter and a JDK 17+ (Android Studio's bundled one works).

```sh
pnpm install

# API + web together (applies local D1 migrations first):
#   API on http://localhost:8787, web on http://localhost:5173 (open this one; it forwards /api)
pnpm dev
```

One service alone: `pnpm dev:api` or `pnpm dev:web`. The Android app: `pnpm dev:mobile` (`flutter run` in `apps/mobile`); from the emulator the local API is `--dart-define=API_URL=http://10.0.2.2:8787`. See [apps/mobile/README.md](apps/mobile/README.md).

## Scripts (from the repo root)

| Command | What it does |
|---|---|
| `pnpm dev` | API + web (migrates the local database first) |
| `pnpm lint` | oxlint, then ESLint |
| `pnpm typecheck` | TypeScript in every workspace (Turborepo, cached) |
| `pnpm test` | Vitest across packages and apps |
| `pnpm build` | Build every workspace that has a build |
| `pnpm check` | Everything CI runs: env check, lint, typecheck, tests |
| `pnpm check:env` | Fail if a committed `.env` file has a plaintext value |

Android checks: `cd apps/mobile && flutter analyze && flutter test`, and `(cd android && ./gradlew testDebugUnitTest)` when Kotlin changed.

## How work flows

- Work happens on `develop`; `main` changes only through a pull request from `develop` ("ship"), merged with a merge commit.
- Commit messages are Conventional Commits. The type decides the release version: merging to `main` runs CI, tags the release (semantic-release), deploys both Workers, and builds the signed Android APK onto the release.
- Every API endpoint has a [Bruno](bruno/README.md) request. Every UI change follows the [guidelines](docs/guidelines/README.md).
- Details: [docs/conventions.md](docs/conventions.md) and, for the Android build, [apps/mobile/docs/release.md](apps/mobile/docs/release.md).

## Privacy and security

- Bank message text stays on the phone, encrypted with a Keystore key. The server gets parsed fields and a content hash only ([ADR 0025](docs/adr/0025-sms-capture-and-review.md), [ADR 0027](docs/adr/0027-messages-kept-on-the-phone.md)).
- Money is integer paise, every query is scoped to the signed-in user, sessions follow [ADR 0014 to 0016](docs/adr/), and secrets are committed only encrypted.
- Report a security problem to the repo owner directly; do not open a public issue.

## Docs

- [Progress and next steps](docs/progress.md): read first
- [Performance](docs/performance.md): speed budgets and rules
- [Architecture](docs/architecture.md) · [Database](docs/database.md) · [Feature tracker](docs/features.md)
- [Environment and secrets](docs/environment.md) · [Conventions](docs/conventions.md) · [Releases](docs/release.md)
- [Guidelines](docs/guidelines/README.md): [design](docs/guidelines/design.md), [states](docs/guidelines/states.md), [structure](docs/guidelines/structure.md), [coding](docs/guidelines/coding.md)
- [Bruno collection](bruno/README.md) · [Decision records](docs/adr/)
- Android app: [apps/mobile/README.md](apps/mobile/README.md) and [apps/mobile/docs](apps/mobile/docs/README.md)
