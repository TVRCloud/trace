# 0018. Layered folder structure inside the apps, enforced by lint

- Status: Accepted
- Date: 2026-11-28
- Builds on: [0013](0013-pnpm-turborepo-feature-folders.md)

## Context

After the first UI work, a few files held many components:
- web `landing-page.tsx`: 7 components;
- mobile `auth-form.tsx`: 2 screens and their helpers;
- mobile `visuals.tsx`: 3 visuals, a hook and helpers.

Route files also carried logic (sign-out, launch state), so the code was clustering. The owner asked for a researched, standard structure, with reusable functions and hooks in their own places.

Sources compared:
- **bulletproof-react:** shared folders plus `features/<name>/{api,components,hooks,utils,types}`; one-way imports enforced with ESLint; no barrel files (they hurt Vite tree-shaking); kebab-case names; `@/` imports.
- **Expo:** `src/app` is for routes only; keep route files thin and rendering a screen; `components/`, `hooks/`, `utils/` alongside; colocated tests.
- **TanStack Router:** `-` prefixed files let helpers live inside `routes/`. We don't use that, so routes stay routes.
- **Feature-Sliced Design:** seven layers with slices and segments. Its own docs advise against adopting it when the current structure works, and it's more ceremony than an app our size needs.

## Decision

The bulletproof-react layout in both apps, documented in [structure.md](../guidelines/structure.md#inside-an-app-web-and-mobile).

- **Layers:** shared (`components`, `hooks`, `lib`, `utils`, `config`, `types`, `theme`), then `features/<name>/` with only the subfolders it needs, then routes.
- **Enforced in `eslint.config.js`, no extra resolver needed:**
  - `no-restricted-imports`, generated per feature from the folders on disk: shared code can't import features or routes, features can't import each other or routes, and `../../` is banned.
  - `eslint-plugin-check-file`: kebab-case files and folders.
  - `max-lines` warning at 250.
- Thin routes, one component per file, and no barrel files are review rules.
- Mobile env is read once in `config/env.ts` with zod.
- Mobile pure-function tests run through a Vitest project in the root config.

## Consequences

- Every new file has an obvious home (the "Where new code goes" table). Lint flags a feature reaching into another feature, which keeps features independent.
- Composition happens in routes: for example, the landing page receives `signedIn` from its route instead of importing the auth feature.
- New features are picked up by the lint rules automatically (the config reads `features/`).
- Small features cost one level of folders. Accepted for consistency.
- Behaviour is unchanged: 74 tests pass, the web bundle is unchanged (105 KB gzipped), and the Android bundle builds.
