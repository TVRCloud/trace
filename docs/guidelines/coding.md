# Coding guidelines

How code is written in Trace, in every app and package. Pair it with [structure.md](structure.md) (where code goes) and [design.md](design.md) (how UI looks). Lint and typecheck enforce what they can (`pnpm check`); the rest is review.

## 1. Language and types

- **TypeScript in strict mode** everywhere (`noUncheckedIndexedAccess` included). No `any`. Use `unknown` and narrow it.
- **Types come from the source of truth:**
  - Request shapes: `z.infer` of the zod schema. In `packages/shared` the schema sits in `<name>-schemas.ts`; the pure `<name>.ts` re-exports the inferred types with `export type { ... } from "./<name>-schemas"` (erased at build, so no zod is pulled in).
  - Response shapes: the Hono typed client (`AppType`).
  - Rows: the Drizzle schema.
  - Never hand-write a duplicate type.
- `type` over `interface`, unless you're extending a library's interface (`declare module`).
- Import types with `import type` (`verbatimModuleSyntax` requires it).

## 2. Naming

| Thing | Convention | Example |
|---|---|---|
| Files and folders | kebab-case (lint) | `sign-in-form.tsx`, `use-sign-out.ts` |
| React components | PascalCase export, one per file | `export function SignInForm` |
| Hooks | `use` + verb or noun | `useSignOut`, `useLaunchState` |
| Functions | verb first | `safeRedirect`, `applyAuthErrors`, `capExpiresAt` |
| Booleans | `is` / `has` / `can` / `should` | `isFresh`, `signedIn` |
| Constants | UPPER_SNAKE for fixed values | `PASSWORD_MIN`, `SESSION_MAX_AGE_MS` |
| Query options | `<thing>Query` | `sessionQuery` |
| Error codes | UPPER_SNAKE in `ErrorCode` | `RATE_LIMITED` |

Units go in the name when they're not obvious: `expiresAtMs`, `amountPaise`, `SESSION_IDLE_SECONDS`.

## 3. Functions, hooks and components

- **Pure functions go in `utils/`:** no React, no I/O, deterministic, unit-tested. If two features or both apps need one, move it up (`src/utils/`, then `packages/shared`).
- **Hooks go in `hooks/`.**
  - A hook is a function that uses other hooks (state, effects, queries).
  - Keep business rules out of hooks: a hook calls a pure function.
- **Components render:** keep logic in hooks and utils, and props small and explicit.
  - Split a component once it does two jobs, or past ~150 lines; lint warns at 250 per file (blank lines and comments count). Split a file by moving a whole concern out (reads, posting, net worth); never disable the rule.
- **Routes compose** features and hold only route concerns (guards, loaders, params).
- **Prefer:**
  - early returns over nesting;
  - small functions over flags;
  - plain objects over classes.

## 4. Data and state

| Kind | Where |
|---|---|
| Server data | TanStack Query. `queryOptions` live in `features/<f>/api/` and are reused by loaders, guards and components. Query keys start with the feature: `["session"]`, `["transactions", { month }]` |
| Writes | `useMutation`, then invalidate or set the affected queries. After auth changes, refetch the session (`fetchQuery`, staleTime 0) |
| UI state | `useState` / `useReducer` in the component that owns it |
| Shared client state | Context (small) or a tiny external store (`useSyncExternalStore`, as in `lib/theme-store.ts`). No global state library until one is needed |
| Persistent device state (mobile) | `shared_preferences` (flags); the session and saved drafts in Keystore-encrypted native storage (secrets only; see `apps/mobile/CLAUDE.md`) |

- Web routes prefetch in loaders. Screens read the cache and never wait on a waterfall ([performance.md](../performance.md)).
- **Money** is integer paise end to end. Convert only for display.
- **Time:** store Unix ms. `local_date` is the user's calendar day.
- Web mutations refresh what they change in `onSuccess`/`onSettled` and return the promise (`refreshMoney`, `Promise.all(invalidateQueries...)`), never `void`, so the button stays busy until the data is fresh. `freshness-guard.test.ts` enforces it; a new money query key goes in `MONEY_KEYS`.

## 5. API code (apps/api)

- Routes are thin: validate with zod (`createRoute`), call a service, return.
- **Modules** reach each other only through the allow-list in `eslint.config.js` (structure.md). Compose settings and budgets by passing what you already read: `loadPlan` takes `settings`, so a screen reads settings once per request. Budget rules (`budgetLevel`, `monthTotals`, `isNearLimit`) come from `@trace/shared/budgets`; never redo them in a service.
- **Read batches** return rows by name (`readPlan` gives `{ rows, income, budgets, ... }`), never by array position.
- **D1 tests** use `startD1` from `src/test/d1-harness.ts`; never call `getPlatformProxy` in a test.
- **Responses** follow [ADR 0016](../adr/0016-api-response-format.md):
  - Errors come only through `apiError()`.
  - Error statuses are declared with `...errorResponses(…)`.
  - Never put internal details in `message`.
- **Every query is scoped by `user_id`;** another user's record returns 404.
- **CPU budget:** the free plan allows 10 ms per request.
  - No heavy work per request.
  - Read the session with the cookie-cache fast path, `requireAuth()` (ADR 0014).
- **Every new endpoint gets** a Bruno request plus its error cases, and a unit test for its logic.
- Every write route (anything not GET) has an entry in `apps/api/src/lib/write-safety.ts` saying how a repeat stays safe (ADR 0032); a test fails otherwise. Use a client-made id, `X-Base-Updated-At`, a repeat-is-success delete, `X-Occurrence`, or a natural set; `manual-only` needs a reason. Every signed-in write route also mounts `idempotent` (after auth and the limiter); it replays by `Idempotency-Key` only for kind `idempotency-key`, which a route picks only when it cannot be made safe by design. Web writes go through `request(..., { write: true })`, which sends a key.

## 6. Errors

- **Clients:** show `message`, and branch on `code` (never on message text). Map form errors through `authFormErrors` / `applyAuthErrors`.
- **Expected failures** (validation, auth, not found) are values, not exceptions. Throw only for the truly unexpected; the global handlers turn it into a generic 500 and log it.
- **Never swallow an error silently.** If ignoring one is right, say why in a short comment.

### Logging and error tracking (ADR 0019)

- **Report through the interface only:** `reporter.captureError(error, { route, tags, extra })` from `@/lib/telemetry/reporter`. Never import `@sentry/*` outside `lib/telemetry/`.
- **API logs:** `log(level, "area.event", fields)` from `lib/telemetry/log`. Event names are fixed, dotted and lowercase (`auth.sign_in`, `job.failed`). Request id, user id, platform and version are added automatically.
- **Never log or send:** passwords, tokens, cookies, emails, names, phone numbers, amounts, balances, SMS text, account, card or UPI numbers. `redact` masks these, but don't pass them in the first place.
- **Ids only:** a user is their id. No IP addresses.
- **What to report:** unexpected failures (5xx, bugs, crashes). Expected outcomes (4xx, validation, signed out) are handled by the UI and not reported.
- **Account events:** an audit event for each one (add the path to `lib/telemetry/audit.ts`).
- **New service:** a new adapter file plus the one line in `reporter.ts`, nothing else.

## 7. Config and secrets

- **Env is read in one place and validated:**
  - web: `VITE_` values read through one typed module;
  - api: the `Bindings` type plus `secrets.required`.
- **Secrets** live only in dotenvx-encrypted env files or Worker secrets. They're never in code, logs, URLs or client bundles (only `VITE_` values are public on web; the Android app has no secrets in its build).
- **Tokens:**
  - Session tokens never appear in JSON or JavaScript-reachable storage on web (ADR 0015).
  - Mobile keeps the session cookie in Keystore-encrypted native storage, never in Dart prefs or files.

## 8. Imports

- Use `@/` for anything outside the current feature folder; use relative imports inside it. `../../` is a lint error.
- **No barrel `index.ts` files:** import the file itself.
- Order: packages, then `@trace/*`, then `@/…`, then relative.

## 9. Comments and docs

- Comment **why**, not what: decisions, constraints, links to ADRs ("Free plan: 10 ms CPU, ADR 0014").
- **JSDoc** on exported functions and components whose purpose isn't obvious from the name.
- **Same commit** as the code:
  - update the docs it touches (`features.md`, `database.md`, the guidelines);
  - write an ADR for decisions someone will ask "why?" about.

## 10. Tests

- Vitest, with tests colocated: `name.test.ts` next to `name.ts`.
- **Must be tested:**
  - every pure function in `utils/` and `packages/*`;
  - security and session rules;
  - error mapping;
  - anything with branches.
- **API behaviour** is also covered by the Bruno collection (success plus error cases).
- **Test names describe behaviour:** "caps a refresh at createdAt + 30 days", not "works".

## 11. Performance

[performance.md](../performance.md) rules apply to every change. The ones that bite most often:
- Watch the web first-load bundle. Lazy-load what first paint doesn't need (toasts, forms, the auth client).
- No N+1 queries: one request per screen, batch where you can.
- Lists use keyset paging (`{ items, nextCursor }`).

## 12. Git

- Conventional Commits; the type decides the version ([conventions.md](../conventions.md#releases-and-tags)).
- Work on `develop` (contributors: a branch and a pull request into `develop`, [CONTRIBUTING.md](../../CONTRIBUTING.md)); `main` only through the ship PR.
- Small, focused commits, and `pnpm check` green before pushing.
