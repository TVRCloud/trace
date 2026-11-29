# 0001. Stack and monorepo

- Status: Accepted, amended by [0010](0010-single-worker-single-environment.md) and [0013](0013-pnpm-turborepo-feature-folders.md)
- Date: 2026-11-28

## Context

The old app (Next.js with a custom Node server, MongoDB, Redis; Flutter mobile app) is slow and hard to change. Web and mobile share a lot of logic (money maths, validation, SMS parsing) but lived in separate repos and languages.

## Decision

- One npm workspaces monorepo in TypeScript: `apps/api`, `apps/web`, `apps/mobile`, `packages/*`.
- API: Hono on Cloudflare Workers, D1 database, Drizzle ORM, Better Auth, Cron Triggers, R2 for files.
- Web: React and Vite, with Tailwind, shadcn/ui and TanStack Query. Served by the API Worker (see 0010).
- Mobile: Expo (React Native) dev build for Android, with expo-sqlite as the offline store. **Superseded by [0026](0026-flutter-android-app.md): the app is Flutter.**
- Tooling: Vitest, oxlint and ESLint, GitHub Actions.

## Consequences

- One language and shared packages for all apps. The typed Hono client gives web and mobile compile-time API types.
- Workers runtime limits apply: no Node-only packages (nodemailer, web-push), short CPU budget per request. See [architecture risks](../architecture.md#known-risks-and-gaps).
- D1 is SQLite: no stored procedures and no explicit transactions; multi-statement writes use `db.batch()`, which runs as one transaction.
