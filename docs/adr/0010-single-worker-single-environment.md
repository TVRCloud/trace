# 0010. One Worker for web and API, one environment

- Status: Accepted; single-Worker part superseded by [0011](0011-separate-app-and-api-workers.md)
- Date: 2026-11-28
- Amends: [0001](0001-stack-and-monorepo.md) (web hosting moves from Pages to the Worker)

## Context

- Cloudflare now recommends Workers with static assets over Pages for new projects, and new features land there first.
- Web and API on separate `*.workers.dev` hosts would be different sites to the browser. Safari and others block the login cookie across sites, and every API call would also need a CORS preflight.
- The owner wants no spending and no staging: one database, one environment.

## Decision

- One Worker, `trace` (`apps/api`), serves both: requests under `/api/*` run the Hono API; everything else is served from the web build (`apps/web/dist`) with single-page-app fallback. Static asset requests are free and don't count toward the daily request limit.
- One environment: production, deployed by GitHub Actions after CI passes on `main`. `develop` only runs CI.
- One D1 database, `trace-db`. Local development uses Wrangler's local D1 copy and never connects to production.
- Each deploy records a D1 Time Travel bookmark, applies migrations, then deploys code and secrets together.

## Consequences

- Same origin: no CORS, no preflight round trips, and first-party cookies work in every browser.
- One deploy and one set of secrets to manage.
- No staging: changes are tested locally and in CI only. Migrations must be backward compatible (the old Worker serves traffic during the deploy). D1 Time Travel can restore the database to any minute in the last 7 days (free plan) if a release goes wrong.
- The mobile app calls the same Worker at `/api`.

Sources: [Cloudflare: migrate from Pages to Workers](https://developers.cloudflare.com/workers/static-assets/migrate-from-pages/), [Workers vs Pages compatibility](https://developers.cloudflare.com/workers/static-assets/compatibility-matrix), [Pages and Workers converging](https://blog.cloudflare.com/pages-and-workers-are-converging-into-one-experience/).
