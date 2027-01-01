# Trace

Personal finance for India: every rupee leaves a trace, and the app follows it. Track accounts, transactions and budgets on the web and on Android. The Android app reads your bank SMS on the phone, so payments appear without typing them in. The text of your messages never leaves the phone.

Live: https://app.trace-money.workers.dev · API: https://api.trace-money.workers.dev · Latest Android build: [GitHub releases](https://github.com/TVRCloud/trace/releases/latest)

Trace is a faster, leaner rebuild of an earlier expense tracker. "Trace" is a working name.

Trace is open source under the [MIT License](LICENSE), and contributions are welcome: start with [CONTRIBUTING.md](CONTRIBUTING.md).

## What works today

| Area | State |
|---|---|
| Accounts (bank, cash, wallet, savings, investment, credit card), transactions, transfers and categories | Web and Android |
| Plan: what you can still spend, monthly budgets, and a needs, wants and savings split | Web and Android |
| Bills and repeating payments, daily and weekly limits | Web and Android |
| Trends and a weekly recap | Web and Android |
| Bank SMS and bank-app notifications, read on the phone | Android. Confident payments are added by themselves; the rest wait in Review, on both web and Android |
| Notifications inbox | Web and Android, with push on Android |
| Home screen widgets and in-app updates | Android |
| Admin area | Web |
| Not built yet: goals, loans, investment holdings, CSV import and export, tags, web push | See [the feature tracker](docs/features.md) |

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

You need Node 24 or later and pnpm (`corepack enable pnpm`; the version comes from `package.json`). No Cloudflare account and no key from the maintainer.

```sh
git clone https://github.com/TVRCloud/trace.git
cd trace
git switch develop
pnpm install

# Your own throwaway values for local sign-in
export BETTER_AUTH_SECRET="$(openssl rand -hex 32)"
export BETTER_AUTH_URL="http://localhost:5173"
pnpm dev --env-mode=loose
```

Open http://localhost:5173 and sign up with any made-up email. The web app forwards `/api` to the API on http://localhost:8787, and the data stays in a local database. A `DECRYPTION_FAILED` line at start-up is expected; [CONTRIBUTING.md](CONTRIBUTING.md#set-up) explains it.

Maintainers with the private key (`apps/api/.env.keys`, see [docs/environment.md](docs/environment.md)) run plain `pnpm dev`.

One service alone: `pnpm dev:api` or `pnpm dev:web`. The Android app also needs Flutter 3.47 and a JDK 17 or later: run `flutter run --dart-define=API_URL=http://10.0.2.2:8787` in `apps/mobile` to use the local API from the emulator. Without `API_URL` it talks to the live service. See [apps/mobile/README.md](apps/mobile/README.md).

## Scripts (from the repo root)

| Command | What it does |
|---|---|
| `pnpm dev` | API + web (migrates the local database first) |
| `pnpm lint` | oxlint, then ESLint |
| `pnpm typecheck` | TypeScript in every workspace (Turborepo, cached) |
| `pnpm test` | Vitest across packages and apps |
| `pnpm build` | Build every workspace that has a build |
| `pnpm check` | Env check, lint, typecheck and tests. CI also runs the Kotlin parser and Android tests |
| `pnpm check:env` | Fail if a committed `.env` file has a plaintext value |

Android checks: `cd apps/mobile && flutter analyze && flutter test --exclude-tags goldens`, and `(cd android && ./gradlew testDebugUnitTest)` when Kotlin changed.

## Contributing

Read [CONTRIBUTING.md](CONTRIBUTING.md) for setup, rules and how to send a change. In short: fork, branch from `develop`, and open the pull request against `develop`. For a new feature, open an issue first.

## How work flows

- Work collects on `develop`; `main` changes only through a pull request from `develop` ("ship"), merged with a merge commit.
- Commit messages are Conventional Commits. The type decides the release version: merging to `main` runs CI, tags the release (semantic-release), deploys both Workers, and builds the signed Android APK onto the release.
- Every API endpoint has a [Bruno](bruno/README.md) request. Every UI change follows the [guidelines](docs/guidelines/README.md).
- Details: [docs/conventions.md](docs/conventions.md) and, for the Android build, [apps/mobile/docs/release.md](apps/mobile/docs/release.md).

## Privacy and security

- Bank message text stays on the phone, encrypted with a Keystore key. The server gets parsed fields and a content hash only ([ADR 0025](docs/adr/0025-sms-capture-and-review.md), [ADR 0027](docs/adr/0027-messages-kept-on-the-phone.md)).
- Money is integer paise, every query is scoped to the signed-in user, sessions follow [ADR 0014 to 0016](docs/adr/), and secrets are committed only encrypted.
- Report a security problem privately, as [SECURITY.md](SECURITY.md) describes; do not open a public issue.

## Docs

- [Contributing](CONTRIBUTING.md): read first
- [Progress and next steps](docs/progress.md): the maintainer's working notes
- [Performance](docs/performance.md): speed budgets and rules
- [Architecture](docs/architecture.md) · [Database](docs/database.md) · [Feature tracker](docs/features.md)
- [Environment and secrets](docs/environment.md) · [Conventions](docs/conventions.md) · [Releases](docs/conventions.md#releases-and-tags)
- [Guidelines](docs/guidelines/README.md): [design](docs/guidelines/design.md), [states](docs/guidelines/states.md), [structure](docs/guidelines/structure.md), [coding](docs/guidelines/coding.md)
- [Bruno collection](bruno/README.md) · [Decision records](docs/adr/)
- Android app: [apps/mobile/README.md](apps/mobile/README.md) and [apps/mobile/docs](apps/mobile/docs/README.md)

## License

[MIT](LICENSE). The bundled fonts (Inter, Bricolage Grotesque and JetBrains Mono) keep their own SIL Open Font License; the texts are in `apps/mobile/assets/fonts/`.
