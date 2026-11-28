# 0013. pnpm, Turborepo and feature folders

- Status: Accepted
- Date: 2026-11-28
- Amends: [0001](0001-stack-and-monorepo.md) (npm workspaces → pnpm)

## Context

Before any feature code, the owner asked for the best project structure. The repo used npm workspaces with a flat `node_modules`, where any package can import a dependency it never declared. Apps had no agreed internal layout.

## Decision

- **pnpm workspaces** (version pinned in `packageManager`). Strict, isolated installs; Expo supports them from SDK 54. Install scripts run only for packages listed in `allowBuilds`.
- **Turborepo** for the task graph: `typecheck` and `build` run in dependency order and are cached, so unchanged packages are skipped.
- **Feature folders** in every app, with the same feature name across api, web, mobile and shared. The API follows Hono's guidance (modules mounted with `app.route()`, no controllers); routes stay thin and call services.
- **TanStack Router** (file-based, auto code-splitting) for the web app, so URLs map to files and route loaders can prefetch data ([ADR 0007](0007-web-spa-cache-first.md)).
- Layout and rules: [structure.md](../guidelines/structure.md).

## Consequences

- The switch exposed undeclared dependencies (`db` on `drizzle-orm`, `api` on `shared`, every package on `config`, `web` on `wrangler`), now declared. pnpm keeps that from coming back.
- Contributors need `corepack enable pnpm` once.
- If a React Native library breaks under isolated installs, the fallback is `nodeLinker: hoisted` in `pnpm-workspace.yaml` (Expo's documented workaround).
- Web and mobile type-check API code through the typed client, so API files they reach import Cloudflare types explicitly instead of using globals.

Sources: [Expo: monorepos (isolated dependencies from SDK 54)](https://docs.expo.dev/guides/monorepos/), [Hono best practices](https://hono.dev/docs/guides/best-practices), [Monorepo tools in 2026](https://dev.to/arenasbob2024cell/monorepo-in-2026-turborepo-vs-nx-vs-pnpm-workspaces-44l2).
