# 0007. Web app as a cache-first SPA

- Status: Accepted
- Date: 2026-11-28

## Context

The old web app fetched each page's data in the browser after its JavaScript loaded, so users saw an empty screen first. Server rendering (SSR) is the usual fix, but Trace's web app is a React + Vite single-page app served as static files by the Worker (ADR 0010), with every screen behind login.

## Decision

Keep the SPA and make it fast without SSR:
- Persist the TanStack Query cache in IndexedDB. Repeat visits render the last known data immediately, then refresh in the background.
- Start each screen's data request together with its code (route loaders or prefetch), not after the component mounts.
- One API request per screen (see [performance rules](../performance.md#rules)).
- Keep the first-load bundle within budget; load heavy screens (charts) on demand.

## Consequences

- No SSR server to run or keep warm. The web app stays static files served by the Worker, and the API stays the only backend.
- The very first visit on a new device still waits for JS and one API call. Repeat visits, the common case for a daily finance app, are instant.
- Cached data on a shared computer is visible until sign-out. Sign-out must clear the persisted cache.
- If first-visit speed ever matters more (e.g. a public landing page), that page can be pre-rendered statically on its own.
