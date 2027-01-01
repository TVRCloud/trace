# Conventions

## Git workflow

- The maintainer commits on `develop`. Everyone else works on a branch in their fork and opens a pull request into `develop` ([CONTRIBUTING.md](../CONTRIBUTING.md)); it's merged with a merge commit.
- `main` changes only through a pull request from `develop`, opened when the owner says "ship". The owner decides when it's merged.
- Never commit or push to `main` directly.
- Commit messages follow [Conventional Commits](https://www.conventionalcommits.org/): `feat:`, `fix:`, `docs:`, `chore:`, `refactor:`, `test:`. Add a scope when it helps, e.g. `feat(api): ...`.
- The Pre-check workflow runs on pull requests only, not on pushes to `develop` (the same checks run locally before each commit) and not on `main` after a merge. It must pass before a ship PR can merge. Only ship PRs change `main`, and GitHub tests a PR on its merge result, so the merged tree is the tree that was tested; Deploy therefore waits for Release, not for a second Pre-check. "Require branches to be up to date" stays off for `main`: `develop` never contains `main`'s merge commits, so it would block every ship. Pre-check jobs: `Pre-check: web, API and SMS parser` (the required one) and, in parallel, `Pre-check: Android app (Dart 1 of 2)` (analyze plus Dart test shard 0), `(Dart 2 of 2)` (shard 1, `flutter test --total-shards 2`) and `(Kotlin)` (Gradle unit tests). A small `Detect Android-related changes` job gates the three Android jobs: they always run, but skip their Flutter and Gradle steps when no Android-related path changed.
- Workflow names carry a stage prefix: `Pre-check:` runs on pull requests, `PR:` only on pull requests, `Ship:` after a merge to main. CodeQL is GitHub's default setup and keeps its own name. The main ruleset requires the check named `Pre-check: web, API and SMS parser`, so renaming that job means updating the ruleset in the same change.
- After a ship with a release, the `Ship: Android APK` workflow attaches a signed APK to the GitHub release (ADR 0022).

## Deploys

- One environment: production, on Cloudflare's free plan. Deployed automatically after the Release workflow succeeds on `main` (Pre-check already passed on the ship PR) (`.github/workflows/deploy.yml`). `develop` never deploys.
- Migrations must be backward compatible: add columns and tables freely; remove or rename only in a later release, after the code stops using them.
- If a release breaks data, restore with D1 Time Travel using the bookmark printed in the `Ship: Deploy web and API` run summary.

## Releases and tags

- Every merge into `main` creates a version tag (`vX.Y.Z`) and a GitHub release automatically ([semantic-release](https://semantic-release.gitbook.io), `.github/workflows/release.yml`).
- The version comes from commit types since the last tag: `fix:` gives a patch, `feat:` a minor, `BREAKING CHANGE:` in the body (or `feat!:`) a major. Docs and chores alone don't release.
- Before launch the app stays on `0.x` (first tag `v0.1.0`).
- Merge ship PRs with **Create a merge commit** (the only merge option enabled), so every commit on `develop` reaches the release notes.
- A release is titled `Trace vX.Y.Z: <Headline>`, the ship PR title without `Release vX.Y.Z: ` and `(#NN)`, first letter capitalised (a step in `release.yml`; plain `Trace vX.Y.Z` if the subject doesn't match). Deploy and Android runs are named after the ship (`run-name`).
- Release notes are the changelog. There's no `CHANGELOG.md` file, so nothing is ever committed back to `main`.
- PRs get labels automatically from the paths they touch (`.github/labeler.yml`), except PRs from forks: api, web, mobile, db, packages, docs, ci, dependencies, env.

## Repository security

The repo is public. These are on, and shouldn't be turned off:
- Rulesets: `main` takes changes only through a PR whose `Pre-check: web, API and SMS parser` check passes; no force-push or deletion for anyone. `develop` can't be force-pushed or deleted. Release tags `v*` can't be moved or deleted.
- Secret scanning with push protection, Dependabot alerts and security updates, CodeQL code scanning, and private vulnerability reporting ([SECURITY.md](../SECURITY.md)).
- No PR per change for the maintainer: work collects on `develop` and goes out in the ship PR. There are no weekly Dependabot version-update PRs; before each ship, check `pnpm outdated -r` and apply updates on `develop` (Expo packages with `npx expo install --fix`).
- GitHub Actions: the default token is read-only; each workflow asks only for the permissions it needs, and every action is pinned to a full commit SHA.

## Code

- TypeScript everywhere, strict mode.
- Validate every API input with Zod. Request and response schemas live in `packages/shared` when web or mobile also need them.
- Money is an integer number of minor units in code as well as in the database. Convert to a display string only in the UI.
- Never format or parse money with floats. Use the helpers in `packages/shared`.
- API routes are defined with `@hono/zod-openapi`, so `/openapi.json` stays correct.
- Every database query filters by `user_id`.

## API responses

Every endpoint follows [ADR 0016](adr/0016-api-response-format.md):

- **Success:** the resource itself (200), 201 on create, 204 on delete. Lists return `{ items, nextCursor }`.
- **Errors:** `{ code, message, issues? }`, sent with `apiError(c, status, code, message?)` from `lib/errors.ts`. Never `c.json({ error })` by hand, and never put internal details in `message`.
- **Codes:** use `ErrorCode` from `@trace/shared`, and add a new code there first. Clients branch on `code`, never on `message`.
- **Status:** 400 invalid input, 401 no session, 403 not allowed, 404 unknown or not yours, 409 conflict, 429 rate limited, 500 unexpected.
- **OpenAPI:** declare each error status with `...errorResponses(400, 401)` in the route's `responses`.
- **Bruno:** each endpoint has its success request plus a request for each meaningful error.

## Database changes

1. Edit the schema in `packages/db/src/schema/`.
2. Run `pnpm --filter @trace/api db:generate` to create a migration in `apps/api/drizzle/`.
3. Apply locally with `pnpm --filter @trace/api db:migrate:local`.
4. Update [database.md](database.md) in the same commit.

Never edit a migration that has been applied to production. Add a new one.

## Documentation

- [features.md](features.md): update the feature's status in the same commit as the work.
- [database.md](database.md): update with every schema change.
- [adr/](adr/): add an ADR for any decision that is hard to reverse or that someone would later ask "why?" about.
- Keep the root `README.md` setup steps working.
