# Conventions

## Git workflow

- All work is committed on `develop`. No feature branches.
- `main` changes only through a pull request from `develop`, opened when the owner says "ship". The owner decides when it's merged.
- Never commit or push to `main` directly.
- Commit messages follow [Conventional Commits](https://www.conventionalcommits.org/): `feat:`, `fix:`, `docs:`, `chore:`, `refactor:`, `test:`. Add a scope when it helps, e.g. `feat(api): ...`.
- CI (lint, typecheck, test) runs on pushes to `main` and on pull requests.

## Code

- TypeScript everywhere, strict mode.
- Validate every API input with Zod. Request and response schemas live in `packages/shared` when web or mobile also need them.
- Money is an integer number of minor units in code as well as in the database. Convert to a display string only in the UI.
- Never format or parse money with floats. Use the helpers in `packages/shared`.
- API routes are defined with `@hono/zod-openapi`, so `/openapi.json` stays correct.
- Every database query filters by `user_id`.

## Database changes

1. Edit the schema in `packages/db/src/schema/`.
2. Run `npm run db:generate -w @trace/api` to create a migration in `apps/api/drizzle/`.
3. Apply locally with `npm run db:migrate:local -w @trace/api`.
4. Update [database.md](database.md) in the same commit.

Never edit a migration that has been applied to staging or production. Add a new one.

## Documentation

- [features.md](features.md): update the feature's status in the same commit as the work.
- [database.md](database.md): update with every schema change.
- [adr/](adr/): add an ADR for any decision that is hard to reverse or that someone would later ask "why?" about.
- Keep the root `README.md` setup steps working.
