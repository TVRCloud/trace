// The `app` Worker: serves the web build as static files and forwards /api/*
// to the `api` Worker over a service binding (ADR 0011). The browser sees one
// origin, so there's no CORS and auth cookies stay first-party. This Worker
// holds no secrets and has no database access.
//
// Only /api/* reaches this code (run_worker_first in wrangler.jsonc); every
// other path is served straight from static assets without running a Worker.

interface Env {
  API: { fetch(request: Request): Promise<Response> };
}

export default {
  fetch(request: Request, env: Env): Promise<Response> {
    return env.API.fetch(request);
  },
};
