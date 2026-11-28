# Trace — project context (handoff from planning chat, 2026-11-28)

Working name: **Trace** ("every rupee leaves a trace, and the app follows it"). Name is temporary; may change later. App will have a section explaining the name's meaning, so any future name must carry a real meaning.

Starter boilerplate is scaffolded (see Target stack). No feature code until the user says go.

## Git / GitHub identity (strict)

- All commits, pushes, PRs and `gh` actions in this repo use the owner's personal GitHub account, never the work account.
- Repo-local git identity is already set; never change global config. Switch the active `gh` account before any `gh` call.

## Goal

Better rebuild of two existing repos (in `~/Documents/GitHub`):

- `expense-tracker` — Next.js 16 + MongoDB (mongoose) + next-auth + Redis, ~770 src files. API areas: accounts, anomalies, budgets, captures, credit-cards, envelopes, forecast, goals, holdings, household, integrations, loans, net-worth, notifications, push, receipts, reconcile, rules, savings-rate, sinking-funds, spend-limit, subscriptions, tax, transactions, weekly-review. Scheduled jobs run via `setInterval` in `server.ts`: reminders, recurring top-up, stale pending SMS promotion, spend-limit summaries (21:00 user local), bill reminders, net-worth snapshots, weekly review, Account Aggregator (AA) consent sync. Also uses web-push, nodemailer, otplib (2FA).
- `expense-tracker-mobile` — Flutter "Expense Companion", Android. Captures bank SMS **and** bank-app notifications, reconciles with backend. Pigeon native APIs: capture, alerts, home widgets, self-update. Features: biometric lock (local_auth), QR scanner, image picker/receipts, speech-to-text, share, file picker.
- `indian-bank-sms-parser` — standalone TS package (tsup, Vitest) parsing Indian bank/UPI SMS. Reuse as `packages/sms-parser`.

## Target stack

Monorepo: npm workspaces, TypeScript, Vitest, oxlint + ESLint, GitHub + GitHub Actions.

- `apps/api`: Hono on Cloudflare Workers, Zod, @hono/zod-openapi, Drizzle ORM, Cloudflare D1, Better Auth (email + password), Wrangler (deploys/secrets), Cron Triggers, R2 weekly backup exports.
- `apps/web`: React + Vite, Tailwind + shadcn/ui, TanStack Query, Recharts, Cloudflare Pages.
- `apps/mobile` (Android): Expo SDK 58 dev build, React Native, Expo Router, TanStack Query, expo-sqlite + Drizzle (on-device DB), expo-secure-store (session), expo-local-authentication (biometric lock), @shopify/flash-list, react-native-reanimated, custom Kotlin Expo module for SMS receiver, local Gradle APK builds, sideloading.
- `packages/`: `shared` (Zod schemas, money helpers in integer paise, budget math), `sms-parser`, `api-client` (typed Hono client), `config` (tsconfig + lint).
- Ops: Sentry, D1 Time Travel, Wrangler environments (staging + production).

## Feasibility verdict: yes. Gaps to plan for

1. Email: nodemailer won't run on Workers. Need Cloudflare Email Service / Resend etc. (Better Auth password reset needs it).
2. Web push: `web-push` npm needs Node crypto. Use a WebCrypto-based lib or test `nodejs_compat`.
3. Workers free plan = 10ms CPU per request; Better Auth scrypt hashing often exceeds it. Plan for $5 paid plan.
4. Receipts: need an R2 bucket for receipt images (stack lists R2 only for backups).
5. Kotlin module needs `NotificationListenerService` too, not only SMS receiver (current app captures bank-app notifications).
6. Not covered yet: home widgets, QR scanner (expo-camera), voice entry, in-app self-update for sideloaded APK.
7. Offline sync between expo-sqlite and D1: conflict rules, deletes, UUID IDs. Hardest part — design before screens.
8. AA (Account Aggregator) service: check provider SDK runs on Workers.
9. Cron: map `setInterval` jobs to Cron Triggers (one 30-min cron dispatching jobs covers 21:00-local summaries).
10. Data migration: MongoDB to D1 one-time script; money to integer paise.

## Suggested build order

1. Monorepo skeleton + `packages/shared` + `packages/sms-parser` (move from `indian-bank-sms-parser`).
2. `apps/api` + Better Auth + D1 schema.
3. `apps/web`.
4. `apps/mobile` + sync design.
5. Data migration from old MongoDB.

## User preferences seen

- Wants research-backed suggestions, not guesses.
- Wait for explicit go before creating folders/code.
