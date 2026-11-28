import { runScheduledJobs } from "./jobs";
import { createAuth } from "./lib/auth";
import { createRouter } from "./lib/router";
import { fastGetSession } from "./lib/session";
import { healthRoutes } from "./modules/health/health.routes";

// The `api` Worker (ADR 0011). Browsers reach it through the `app` Worker's
// service binding at /api; the mobile app calls it directly.
//
// Each feature lives in modules/<feature>/ and is mounted here with .route().
// Keep the chain in one expression so AppType carries every route's types
// to the typed client (packages/api-client).

const app = createRouter()
  .basePath("/api")
  .route("/", healthRoutes);

// Session checks skip Better Auth when its signed cookie cache can answer
// (lib/session.ts, ADR 0014). Everything else under /auth goes to Better Auth.
app.get("/auth/get-session", async (c) => (await fastGetSession(c)) ?? createAuth(c.env).handler(c.req.raw));
app.on(["GET", "POST"], "/auth/*", (c) => createAuth(c.env).handler(c.req.raw));

app.doc("/openapi.json", {
  openapi: "3.1.0",
  info: { title: "Trace API", version: "0.0.0" },
});

export type AppType = typeof app;

// No `satisfies ExportedHandler`: Cloudflare's Request type clashes with the
// standard one when web and mobile type-check this file through api-client.
export default {
  fetch: app.fetch,
  scheduled: runScheduledJobs,
};
