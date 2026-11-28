# 0019. Logging and error tracking behind one switchable interface

- Status: Accepted
- Date: 2026-11-28

## Context

Before this, the API wrote one unredacted JSON line for a crash (path, method, error text, stack), and nothing else. There was no user, platform, version or request id on any line, no record of account events, and the web and mobile apps reported no errors at all. A crash on a phone was invisible.

Constraints:
- **Free tiers only.** Workers Logs on the free plan: 7 days, 0.5 GB a day. Sentry's free Developer plan: 5,000 errors a month, one user.
- **10 ms CPU per request** on Workers Free.
- **Speed first** on web (performance.md).
- **A personal-finance app:** logs and reports must never hold passwords, tokens, emails, amounts, SMS text or account numbers.
- The owner wants Sentry now and the freedom to move to another service later with a small change.

## Decision

**One interface, one switch per app.**
- `ErrorReporter` in `@trace/shared/telemetry` has `captureError`, `setUser(id)`, `setRoute`, `breadcrumb`. App code calls only this.
- Each app has one adapter file per service and one switch file that picks it:
  - api: `lib/telemetry/reporter.ts` uses `lib/telemetry/sentry.ts`.
  - web: `lib/telemetry/reporter.ts` uses `lib/telemetry/sentry.ts`.
  - mobile: `lib/telemetry/reporter.ts` uses `lib/telemetry/sentry.ts`.
- **To switch service:** add `<service>.ts` returning an `ErrorReporter`, and change one line in each `reporter.ts`. No other file names a vendor.
- With no DSN (empty or `REPLACE_ME`) the switch returns `noopReporter`, so local development sends nothing.

**Privacy by construction.**
- Everything leaving a device or the Worker passes `redact` / `scrubSentryEvent`:
  - **Sensitive keys:** password, token, cookie, authorization, session, email, phone, name, amount, balance, OTP, SMS, body, card, UPI, account number and similar are masked.
  - **Sensitive-looking text:** emails, bearer tokens, JWTs, API keys, 9+ digit numbers, UPI ids and rupee amounts are replaced.
  - Bounded to depth 6, 50 keys and 2 KB strings, to protect the CPU budget.
- **Users are identified by their random id only.** Never email or name, and never IP addresses.
- **Off:**
  - Sentry's automatic personal data (web: `dataCollection` all off; mobile: `sendDefaultPii: false`).
  - Screenshots, view hierarchy, session replay and performance tracing.
  - Console breadcrumbs.
  - Query strings, removed from every URL.
- Tests prove the redaction (`telemetry.test.ts`, `sentry.test.ts`).

**API logging (Workers Logs).**
- `requestContext` middleware runs first on every request:
  - It sets a request id (Cloudflare's ray id) and reads the client header `x-trace-client: web/<build>` or `android/<version>`, validated against a pattern.
  - It runs the request inside an `AsyncLocalStorage` context and returns `x-request-id`.
  - It writes one `http.request` line: method, route pattern, status, duration, user id, platform, version. It skips `/api/health`.
- The session check records the user id in the context. Every `log()` line carries request id, user id, platform and version automatically.
- **Audit events:** sign-up, sign-in, sign-out, password change and reset, session revokes, profile update and account delete. Each is one line with outcome success or failure, from `lib/telemetry/audit.ts`. Failures are `warn`. No email or IP address.
- **Crashes:** `http.unhandled_error` is logged redacted and sent to the error tracker, and the client gets the generic 500 (ADR 0016). Failed cron jobs are wrapped by `runJob` (`job.failed`).
- **Sentry on the Worker without its SDK:** one envelope POST through `fetch` inside `waitUntil`, only when an error happens.
  - The SDK wraps every request and would spend CPU on the 99.9% that don't fail.
  - The envelope is Sentry's documented ingest format; stacks are parsed into frames (`stack.ts`) so grouping works.

**Web.**
- The Sentry SDK loads with a dynamic import in idle time after first paint, in its own chunk (no first-load cost; about 2 KB in the main chunk for the wiring).
- A buffered reporter queues errors until it loads.
- Uncaught errors and rejections are caught by our listeners until the SDK's own handlers take over.
- The router's lazy `defaultErrorComponent` (`RouteError`) reports page crashes and loader failures. Unexpected query and mutation failures (5xx, bugs) are reported; expected 4xx are not.
- The user id comes from the session query, and the route plus a breadcrumb from each navigation.

**Mobile.**
- `@sentry/react-native`. Native crash handling is off in Expo Go and on in our own builds.
- The root layout exports `ErrorBoundary` (`ScreenError`), so a crashed screen shows a retry and a reference instead of a blank app.
- Screen path and user id come from `useTelemetry`; queries are reported as on web.

## Consequences

- One place per app to change service. No vendor imports in features, routes or screens.
- Server logs answer "who, where, from which app and version, and what happened before", keyed by request id. Client reports carry the same user id and, where known, the request id.
- **Sentry project settings to turn on once:**
  - "Prevent storing of IP addresses".
  - Server-side data scrubbing, as a second layer.
- **Source maps (web):** the production deploy builds with hidden source maps, injects debug ids and uploads them with `@sentry/cli` using `SENTRY_AUTH_TOKEN`, a secret of the GitHub `production` environment only. The maps are then deleted, so the site never serves them. Android source maps wait for release builds (EAS).
- **Not done yet:**
  - Alerts beyond Sentry's default email.
- The API's release tag is a constant in `reporter.ts`; bump it with releases.
