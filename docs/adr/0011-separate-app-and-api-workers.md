# 0011. Separate app and api Workers joined by a service binding

- Status: Accepted
- Date: 2026-11-28
- Supersedes: the single-Worker part of [0010](0010-single-worker-single-environment.md) (one environment and one database still stand)

## Context

The owner wants the frontend and backend kept apart for clearer management and security. Two Workers on different hosts would normally need CORS, and the browser would send a preflight before most API calls, against the speed goal.

## Decision

- **`api`** (`apps/api`, `https://api.trace-money.workers.dev`): API, auth, cron jobs. The only Worker with secrets and the D1 binding. The mobile app calls it directly.
- **`app`** (`apps/web`, `https://app.trace-money.workers.dev`): the web build as static files, plus a few lines that forward `/api/*` to `api` over a **service binding**. No secrets, no database access.
- The browser only ever talks to `app`, so there's no CORS, no preflight, and auth cookies are first-party on the `app` origin. `BETTER_AUTH_URL` is the `app` origin.
- Deploy order: migrations, then `api` (with secrets), then `app`.

## Consequences

- Separate code, config and deploys; each Worker can be rolled back on its own. The public frontend can't read secrets or the database.
- Service binding calls aren't billed as extra requests; static asset requests are free. Cloudflare bills one request and the CPU time across both Workers. Whether the forwarding CPU counts toward `api`'s 10 ms free-plan limit isn't documented: measure login on the first deploy.
- A request reaching `api` via `app` arrives with the `app` host in its URL, which is what Better Auth expects for browser sessions.

Sources: [Workers pricing: service bindings, static assets](https://developers.cloudflare.com/workers/platform/pricing/), [Service bindings](https://developers.cloudflare.com/workers/runtime-apis/bindings/service-bindings/).
