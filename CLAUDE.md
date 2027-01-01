# Trace

Personal finance monorepo: Hono API on Cloudflare Workers (D1, Drizzle, Better Auth), React web app, Flutter Android app (`apps/mobile`, ADR 0026). Start with [README.md](README.md) and [docs/](docs/). **Continuing the work? Read [docs/progress.md](docs/progress.md) first:** current state, open items, how the owner works. Then [docs/handover.md](docs/handover.md): the task in flight, what's done, what's next. Keep it updated after every step.

## Guidelines (read before every change)

Follow [docs/guidelines/](docs/guidelines/README.md). Read the file that matches the change first, and run its checklist before committing:
- UI (web or mobile): [design.md](docs/guidelines/design.md), and [states.md](docs/guidelines/states.md) for empty, loading, error, offline and the other states.
- Where code goes, layers, imports: [structure.md](docs/guidelines/structure.md).
- How code is written (types, naming, hooks vs utils, data, errors, tests): [coding.md](docs/guidelines/coding.md).

When a guideline and the code disagree, fix one of them in the same commit; never leave them out of step.

## Rules

- Code is written by Sonnet: every subagent that writes or edits code is started with `model: "sonnet"`. The lead session plans, reviews and commits; research, audits and reviews may use any model.
- Work on `develop` only (outside contributors: a fork and a pull request into `develop`, [CONTRIBUTING.md](CONTRIBUTING.md)). `main` changes only through a PR from `develop` when the owner says "ship". See [docs/conventions.md](docs/conventions.md).
- Use Conventional Commits: the type decides the release version (see docs/conventions.md#releases-and-tags). Merge ship PRs with a merge commit; don't squash.
- Use the owner's personal GitHub account for every git and `gh` action, never the work account. Repo-local git config already sets this; never change global git or `gh` state.
- Keep personal names out of project identifiers (package ids, app names).
- The old repos `../expense-tracker` and `../expense-tracker-mobile` are the reference for behaviour. Don't copy their structure.
- The Android app (`apps/mobile`) is the old Flutter app made to work with Trace: audit it for security and quality whenever you work on it (checklist in `apps/mobile/CLAUDE.md`, "Inherited code"). A finding you can't fix now goes in `docs/progress.md`.
- Free tiers only (no paid Cloudflare plan): respect the 10 ms CPU limit per request. Two Workers: `app` (web, forwards /api over a service binding) and `api` (backend, secrets, D1). One environment (production from `main`), one D1 database.
- No feature code until the owner says go. Docs and research are fine.
- Speed is the top goal. Every change follows [docs/performance.md](docs/performance.md).
- UI follows [docs/guidelines/design.md](docs/guidelines/design.md): tokens only from `packages/ui-tokens`. Web is fully fluid: no fixed px widths or px font sizes; shadcn components; import `cn` from `@/lib/utils`. Mobile reproduces the old Flutter app's screens and flows; web is designed to match its look.
- Research before deciding. Record lasting decisions as ADRs in `docs/adr/`.
- Update `docs/features.md` and `docs/database.md` in the same commit as the change.
- Keep [docs/progress.md](docs/progress.md) current: update it (state, release, open items, gotchas) in the same commit as any change that moves the project, and always before a ship. It's how every new session continues the work.
- Every API endpoint has a request (with docs and tests) in `bruno/<feature>/`, added in the same commit. Rules: [bruno/README.md](bruno/README.md).
- API responses follow [ADR 0016](docs/adr/0016-api-response-format.md): errors are `{ code, message, issues? }` via `apiError()`; see docs/conventions.md#api-responses.

## Secrets

- Env files are encrypted with dotenvx and committed. Never commit `.env.keys` or a plaintext value; `pnpm check:env` must pass. Never run `dotenvx protect` (it edits global git config). See [docs/environment.md](docs/environment.md).

- Cloudflare: Trace has its own account, logged in only inside this repo (`.cloudflare/`). Run Wrangler only through `pnpm --filter @trace/api wrangler ...` (no `--`: pnpm 12 passes it through to Wrangler) or the `cf:*` scripts, never bare `npx wrangler`.

## Structure

- pnpm workspaces + Turborepo. Follow [docs/guidelines/structure.md](docs/guidelines/structure.md) (ADR 0018): shared → features → routes; features never import each other; thin routes; one component per file; hooks in `hooks/`, pure functions in `utils/`, API calls in `api/`; kebab-case; no barrel files. ESLint enforces the layers. Declare every dependency in the package that uses it.

## Key conventions

- Money: integer minor units (paise). Ids: UUIDv7 text. Timestamps: integer Unix ms. Soft delete with `deleted_at`.
- Every query is scoped by `user_id`.
- Internal packages export TypeScript source; no build step between them.

## Commands

`pnpm dev` (api + web), `pnpm dev:all` (api + web), `pnpm lint`, `pnpm typecheck`, `pnpm test`, `pnpm dev:api`, `pnpm dev:web`, `pnpm dev:mobile` (`flutter run` in apps/mobile). Mobile checks: `cd apps/mobile && flutter analyze && flutter test`. Schema: `packages/db/src/schema/`. Database: `pnpm --filter @trace/api db:generate`, `pnpm --filter @trace/api db:migrate:local`.
