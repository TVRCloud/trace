# Project structure

How the repo is laid out, what may import what, and where new code goes. Decision record: [ADR 0013](../adr/0013-pnpm-turborepo-feature-folders.md).

## Top level

```
trace/
├── apps/                    Deployable things
│   ├── api/                 Worker `api`: HTTP API, auth, cron jobs
│   ├── web/                 Worker `app`: web app + /api forwarding
│   └── mobile/              Flutter Android app (own layout, see apps/mobile/docs; ADR 0026)
├── packages/                Code shared by apps (never deployed alone)
│   ├── shared/              Zod schemas, money, ids, dates: no runtime deps on apps
│   ├── db/                  Drizzle schema (D1 and the phone's SQLite)
│   ├── api-client/          Typed Hono client for `api`
│   ├── ui-tokens/           Design tokens for web and mobile (+ generated tokens.css)
│   ├── sms-parser/          Bank SMS parser (Phase 2)
│   └── config/              Shared tsconfig
├── docs/                    Architecture, database, decisions (adr/), features
├── bruno/                   Bruno collection: every API endpoint, with tests (bruno/README.md)
├── scripts/                 Repo scripts (e.g. env encryption check)
├── .github/                 CI, deploy, release, labeler
├── package.json             Root scripts and dev tools
├── pnpm-workspace.yaml      Workspaces, overrides, allowed install scripts
└── turbo.json               Task graph and caching
```

## Dependency rules

```
apps/web ──┐
apps/mobile┼──▶ packages/api-client ──(types only)──▶ apps/api
apps/api ──┴──▶ packages/db ──▶ packages/shared
                packages/shared
```

1. Apps import packages. Packages never import apps, with one exception: `api-client` imports `AppType` from `apps/api` **as a type only**, so web and mobile get compile-time API types with no runtime code from the API.
2. Apps never import each other.
3. Every dependency a package uses is declared in its own `package.json`. pnpm enforces this.
4. Internal packages export TypeScript source (`"exports": "./src/index.ts"`); each app's bundler compiles them. No build step between packages.
5. Code in `apps/api` that web or mobile type-check (through `AppType`) imports Cloudflare types explicitly (`import type { D1Database } from "@cloudflare/workers-types"`) instead of relying on globals.

## apps/api (Worker `api`)

```
src/
├── index.ts            Builds the app: mounts every module with .route(), auth, OpenAPI doc
├── env.ts              Bindings and secrets type
├── lib/                Cross-cutting code
│   ├── auth.ts         Better Auth (one instance per isolate)
│   ├── password.ts     PBKDF2 hashing (+ password.test.ts)
│   ├── session.ts      Fast session check, requireAuth middleware (+ session.test.ts)
│   ├── session-policy.ts  Session rules: timeouts, token stripping (+ test)
│   ├── errors.ts       Error shape, apiError(), global 404/500 handlers (+ test)
│   ├── db.ts           Drizzle on D1
│   ├── mail/           Account email (ADR 0034): transport.ts (the only Gmail code), templates.ts, deliver.ts
│   └── router.ts       createRouter(): one OpenAPIHono per module, shared 400 error shape
├── modules/<feature>/  One folder per feature
│   ├── <feature>.routes.ts    Route definitions (zod-openapi) and handlers; thin
│   ├── <feature>.service.ts   Business logic; no HTTP types
│   ├── <feature>.reads.ts     Optional: the read side, when the service grows past 250 lines
│   └── <feature>.test.ts      D1 tests are <topic>.d1.test.ts
├── test/d1-harness.ts  Test helpers only (startD1, meter, raceBeforeWrite); never imported by the Worker
└── jobs/index.ts       Cron entry point; one file per job as they arrive
drizzle/                Generated SQL migrations (never edit an applied one)
```

- Follows Hono's guidance: compose with `app.route()`, no controller classes. Keep the mount chain in one expression so `AppType` carries every route's types.
- Routes validate input with Zod and call a service. Services take plain values and the db, so they're testable without HTTP.
- Request schemas that web or mobile also need live in `packages/shared/src/<feature>-schemas.ts`, next to the pure `<feature>.ts` (constants, types, functions, no zod). The web's first-load code imports only the pure file, so zod stays out of the entry chunk; the API and lazy forms import the schemas file. OpenAPI-only response shapes used by two modules (for example `BudgetSchema`) go in `apps/api/src/lib/`, never in another module's routes file.
- **Module boundaries** (ESLint, `API_MODULE_IMPORTS` in `eslint.config.js`): a module imports `lib/` and `@trace/*` freely, but another module only through its listed file. Base modules (`settings`, `transactions`, `budgets`, `captures`) import no other module; `plan` composes `budgets` and `settings`; `overview`, `insights`, `review` and `recurring` compose the base modules and `plan` (`overview` also reads `accounts.reads`, `recurring.service` and `notifications.service` so Home needs one request). `lib/` never imports a module. Tests may import any module. To allow a new edge, add it to the list in the same commit and say why.
- One route file per resource: the captured-message endpoints (`/captures/*`) are in `modules/captures/captures.routes.ts`, the Review inbox (`/review/*`) in `modules/review/review.routes.ts`.

## Inside an app (web and mobile)

The web app and the API use these layers ([ADR 0018](../adr/0018-app-folder-structure.md), after [bulletproof-react](https://github.com/alan2207/bulletproof-react/blob/master/docs/project-structure.md)); the Android app has its own layout (see apps/mobile specifics below). Code flows one way, **shared → features → routes**, and ESLint enforces it (`eslint.config.js`).

```
src/
├── app/ or routes/   Routes only, kept thin: guards, loaders, URL params; they render a feature component
├── components/
│   ├── ui/           Primitives (web: shadcn, restyled; mobile: Text, Button, TextField)
│   ├── brand/        BrandMark, HeroCard, CategoryTile
│   └── layout/       Page chrome (web AppHeader)
├── features/<feature>/
│   ├── api/          TanStack Query options and mutations (calls to the API)
│   ├── components/   One component per file
│   ├── hooks/        use-*.ts for this feature
│   ├── utils/        Pure functions: no React, unit-tested
│   └── types.ts
├── hooks/            Shared hooks (use-theme, …)
├── lib/              Preconfigured libraries (auth-client, query-client, api-client, haptics, cn)
├── utils/            Shared pure functions
├── config/           Env, validated with zod at startup
└── types/            Shared types
```

Only create a folder when something goes in it.

**Rules (lint errors unless noted):**

1. **Shared code** (`components`, `hooks`, `lib`, `utils`, `config`, `types`, `theme`) never imports `@/features/*` or routes.
2. **A feature** imports only itself and the shared layer, never another feature. When two features need the same thing, move it to the shared layer, or compose them in a route (example: the landing page gets `signedIn` from its route, which reads the auth session).
3. **Inside a feature,** use relative imports (`../hooks/use-loop`). Anywhere else, use `@/`. `../../` is an error.
4. **Routes stay thin** (review rule): `routes/_app.tsx` is a guard plus `<AppHeader actions={<SignOutButton />} />`.
5. **One component per file,** with a `max-lines` warning at 250 (every line counts: blanks and comments too). **No barrel `index.ts` files;** import the file itself.
6. **Kebab-case** file and folder names (`check-file` plugin). Framework-named route files (`__root.tsx`, `_app.tsx`, `_layout.tsx`) are exempt.
7. **Tests sit next to the code** (`safe-redirect.test.ts`). Pure functions in `utils/` get tests.
8. **Code shared between web and mobile** (rules, error messages, money, ids) lives in `packages/shared`, and design tokens in `packages/ui-tokens`.

### apps/web specifics

- `routes/` holds TanStack Router file routes (`_auth`, `_app` pathless layouts; `routeTree.gen.ts` is generated and committed).
- `app/router.ts` and `app/provider.tsx` wire the app. `main.tsx` mounts it, and `worker.ts` is the `app` Worker.
- `lib/utils.ts` (`cn`) keeps its shadcn name so the shadcn CLI still works.
- Routes: `/` (landing), `/sign-in`, `/sign-up`, `/forgot-password` (`_auth`), `/reset-password` and `/verify-email` (email links, open signed in or out), and, signed in (`_app`): `/overview`, `/transactions`, `/accounts`, `/review`, `/plan`, `/settings`. `/app` redirects to `/overview`.
- Shell: `components/layout/app-shell.tsx` (floating sidebar from 48rem, a sheet and the bottom tab bar under it), `page-header.tsx`, `components/navigation/` (nav items and groups, sidebar and its rows, command palette, bottom tab bar, account menu, bell).
- Features today: `auth`, `landing`, `overview`, `transactions`, `accounts`, `review`, `plan`, `settings`, `entry` (most are placeholders until Phase 1).

### apps/mobile specifics

The mobile app is Flutter ([ADR 0026](../adr/0026-flutter-android-app.md)) and keeps its own layout, rules and checklists in `apps/mobile/CLAUDE.md` and `apps/mobile/docs/` (feature map, design system, architecture). The TypeScript layers above apply to web only; lint ignores `apps/mobile`. Mobile calls the API through the Dart clients in `lib/core/api/`, which mirror the Hono routes by hand.

## Where new code goes

| I'm adding… | Put it in |
|---|---|
| A table or column | `packages/db/src/schema/`, then `pnpm --filter @trace/api db:generate` |
| An API endpoint | `apps/api/src/modules/<feature>/`, mounted in `apps/api/src/index.ts`, plus a request in `bruno/<feature>/` |
| A schema used by API and a client | `packages/shared/src/schemas/<feature>.ts` |
| A money or date helper | `packages/shared/src/` |
| A colour, radius, spacing or font size | `packages/ui-tokens/src/index.ts`, then `pnpm --filter @trace/ui-tokens gen` ([design-system.md](design.md)) |
| A form rule or error message used by web and mobile | `packages/shared/src/schemas/`, `packages/shared/src/auth-errors.ts` |
| A web page | `apps/web/src/routes/` (URL, thin) + `apps/web/src/features/<feature>/components/` (UI) |
| A mobile screen | `apps/mobile/lib/features/<feature>/` (see `apps/mobile/docs/feature-map.md`) |
| A reusable function | `features/<feature>/utils/` (one feature), `src/utils/` (one app), `packages/shared/src/` (web and mobile) |
| A hook | `features/<feature>/hooks/` or `src/hooks/` (shared) |
| A call to the API | `features/<feature>/api/` (TanStack Query options) |
| A scheduled job | `apps/api/src/jobs/` |
| A decision someone will ask "why?" about | `docs/adr/` |

## Naming

- Files: kebab-case (`spend-limit.service.ts`); React components: PascalCase exports in kebab-case files, except where a framework fixes the name (`__root.tsx`, `_layout.tsx`).
- Tests sit next to the code: `*.test.ts`.
- One feature = the same folder name in api, web, mobile and shared (e.g. `transactions`).
