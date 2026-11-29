# Progress and handoff

Where Trace stands and what's next. Written so a new Claude session (or person) can pick up the work without the old chat. Read this after `CLAUDE.md`, then the guidelines in `docs/guidelines/`.

Last updated: 2026-11-29. `main` is at release **v0.9.0** (`55f1f4d`, deployed). `develop` holds Phase 1 (accounts, settings, categories, transactions, Overview, budgets, Review and the capture API, the SMS parser), ready to ship: migrations 0004–0006 run on deploy.

**Keep this file current:** update it in the same commit as any change that moves the project, and before every ship (`CLAUDE.md` rule).

## How the owner works (follow these)

- **Before every implementation:** research best practice on the web, report the plan with sources, and wait for "go". Small fixes the owner asks for directly can just be done.
- **Shipping:**
  - Work happens on `develop`.
  - "ship" means opening a PR from `develop` to `main`.
  - Merge only when the owner says "merge" (or "merge #N"), after its checks pass. Use a merge commit, never squash.
- **GitHub:** use only the personal account: `GH_TOKEN=$(gh auth token --user amegh-ts) gh ...`. Never the work account.
- **Attribution:** no Claude attribution anywhere: commits, PRs, comments.
- **Local servers:** don't start dev servers, the emulator or a browser unless the owner asks. The owner runs `pnpm dev:all` and tests on a real phone with Expo Go.
- **Wrangler:** only through `pnpm --filter @trace/api wrangler <args>`, with no `--` (pnpm 12 passes it on). Never bare `npx wrangler`.
- **Cost:** free tiers only. The Workers Free limit is 10 ms CPU per request.
- **Style:** replies are short and plain. UI must use tokens only. Web is fluid, with no fixed px widths. Mobile keeps the old Flutter app's layout.
- **Docs in the same commit:** update `docs/features.md`, `docs/database.md`, the ADRs and Bruno with every change.

## What's built and live

| Area | State | Where |
|---|---|---|
| Monorepo, CI, deploy, releases | Live | ADR 0001, 0011, 0013; `.github/workflows/` |
| Auth (email + password), hardened sessions | Live | ADR 0014–0016; Bruno `auth/` |
| Web landing, sign-in/up, navigation shell | Live | `apps/web` |
| Mobile: splash, onboarding tour, sign-in/up (two looks: dark and sheet), tab shell | Built; runs in Expo Go and as an APK | `apps/mobile` |
| Squircle corners (web CSS, mobile SVG) | Done | `docs/guidelines/design.md` |
| Logging, audit events, Sentry (api, web, android), source maps | Live | ADR 0019 |
| App controls (sign-in look, screenshots) | Live | ADR 0020 |
| Admin area (role in DB, permissions, users list, activity log) | Live | ADR 0021, `docs/admin.md` |
| Android release APK after each app-changing release, or by hand | Live | ADR 0022, `.github/workflows/android.yml` |
| In-app updates from GitHub releases | Live in the APK | ADR 0023 |
| Accounts (#18): six types, card details, match digits, archive, delete when unused, reorder, net worth trend | On `develop`, web and mobile | ADR 0024, Bruno `accounts/` |
| Settings (#17), categories (#19), transactions and New entry (#20), Overview (#21), budgets (#22) | On `develop`, web and mobile | `docs/features.md`; Bruno `settings/`, `categories/`, `transactions/`, `overview/`, `budgets/` |
| Review inbox and capture sync API (#25, server side) | On `develop`: `POST /api/captures/sync`, `/api/review/*`, web and mobile Review screens | ADR 0025, Bruno `review/` |
| SMS parser (#24) | On `develop`: v6 port, 645 fixtures, compiles under Hermes | `packages/sms-parser` |
| UI states guideline (empty, loading, error, offline...) | Written; applied as pages get built | `docs/guidelines/states.md` |

Not yet checked by hand: none of the Phase 1 screens have been opened in a browser or on a phone yet, and Bruno hasn't run against them. The native capture module (Kotlin, #25) isn't built yet, so nothing on the phone reads SMS yet.

## Production

- **Web:** https://app.trace-money.workers.dev
- **API:** https://api.trace-money.workers.dev
- **Database:** Cloudflare D1 `trace-db`. View it in the Cloudflare dashboard → D1 → Console, or take a read-only snapshot for DBeaver (`wrangler d1 export`, then delete the copy afterwards).
- **Admins:** `pnpm --filter @trace/api admin:grant <email> --remote` (or `admin:revoke`). The owner's account is admin.
- **Sentry:** org `trace-u6`, projects `trace-api`, `trace-web`, `trace-android`, with IP storage off and scrubbing on.
- **APK:** attached to GitHub releases as `trace-<version>-<versionCode>.apk`. First one: v0.8.0, build 6.

## Secrets (names only; never put values in files or chat)

- **GitHub `production` environment:**
  - `CLOUDFLARE_API_TOKEN`
  - `DOTENV_PRIVATE_KEY_PRODUCTION`
  - `SENTRY_AUTH_TOKEN`
  - `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`
- **Android signing key backup:** on the owner's Mac at `~/Documents/trace-android-signing/`, outside the repo. Losing it means users can't update.
- **Env files:** encrypted with dotenvx (`docs/environment.md`). Never commit `.env.keys`.

## Open items and next steps

0. **Before or right after shipping Phase 1:** open each new screen (web: Overview, Transactions, New entry, Accounts, Plan, Review, Settings → Categories; mobile: the same in Expo Go) and run the Bruno folders on Local. Migrations 0004–0006 run on deploy.
0b. **Native capture module (#25, phone side):** a local Expo module (`apps/mobile/modules/trace-capture`, Kotlin) porting the old SmsReceiver, BankNotificationListener, CaptureFilter and encrypted outbox; a Headless JS task that parses with `@trace/sms-parser` and calls `POST /api/captures/sync`; a capture setup screen (SMS permission, notification access, "Allow restricted settings", battery). Can only be tested on a CI-built APK or a local dev build, not Expo Go. Plan in ADR 0025.
1. **Check on a phone:** the latest mobile UI fixes (field borders, auth looks, background height) were made without a device. Confirm on the next APK or in Expo Go.
2. **First real in-app update:** the next app-changing release will be the first time the update flow (download, check, install) runs for real. Watch it.
3. **Responsive pass (mobile):** write "no fixed widths" rules into `design.md` and fix the fixed-width decorative pieces (spend card, donut, onboarding visuals). The owner asked for this; it waits until the screens are confirmed good.
4. **Sentry end-to-end test:** never done. The owner chose to rely on real errors. If wanted: a temporary admin-only test endpoint, confirm the error in Sentry, then remove the endpoint.
5. **Phase 1 issues:** #17–#24 are built on `develop` (#23 is answered by ADR 0025: sideloaded APK keeps SMS capture). #25 has its server side and Review screens; the phone's capture module is item 0b. Close the issues after the ship.
6. **Later:**
   - forgot password (needs an email provider);
   - Google sign-in and passkeys;
   - Play Store build (AAB, without the self-updater);
   - optional GitHub tag protection for `v*`.

## Gotchas learned the hard way

- **react-native-svg on Android:** drawings must use measured numeric `width`/`height` plus a `viewBox` with `preserveAspectRatio="none"`. Percentage sizes broke layouts. No viewBox cut off the bottom pixel row.
- **Squircle borders:** draw them as two filled shapes, never a centred stroke (uneven on Android).
- **Reanimated worklets:** call only `"worklet"` functions or Math inside them.
- **pnpm blocks install scripts** (`allowBuilds`). `@sentry/cli` has no binary in the repo, so CI downloads the pinned, checksum-verified sentry-cli binary.
- **Shared queries:** data queries (accounts, categories, settings, transactions) live in each app's `lib/`, because features can't import each other.
- **`@trace/shared`:** import its root only where zod is fine. In the web's first-load code, use the subpath exports (`@trace/shared/telemetry`, `@trace/shared/admin`) to keep the bundle small.
- **Hono route chains:** `.use()` returns a plain Hono and loses OpenAPI types. Register middleware on the router first, then chain `.openapi()`.
- **CI runs** on PRs and `main` only (not `develop` pushes). Run `pnpm check` locally before every commit.

## Where things are

- **Rules:**
  - `CLAUDE.md`
  - `docs/guidelines/` (design, states, structure, coding)
  - `docs/conventions.md`
- **Decisions:** `docs/adr/` (0001–0025)
- **Feature tracker:** `docs/features.md`
- **Database:** `docs/database.md`
- **Admin guide:** `docs/admin.md`
- **API requests:** `bruno/` (auth, config, admin, app, accounts, settings, categories, transactions, overview, budgets, review)
- **Old apps** (behaviour reference only, don't copy structure): `../expense-tracker`, `../expense-tracker-mobile`
