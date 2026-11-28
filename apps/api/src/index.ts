import { OpenAPIHono, createRoute, z } from "@hono/zod-openapi";
import { createAuth } from "./auth";
import type { Bindings } from "./env";

// One Worker serves the web app's static files and this API (ADR 0010).
// Requests under /api run this code; everything else is served from the
// web build by the assets binding (see wrangler.jsonc).

const healthRoute = createRoute({
  method: "get",
  path: "/health",
  responses: {
    200: {
      description: "Service is up",
      content: { "application/json": { schema: z.object({ ok: z.boolean() }) } },
    },
  },
});

const app = new OpenAPIHono<{ Bindings: Bindings }>().basePath("/api");

const routes = app.openapi(healthRoute, (c) => c.json({ ok: true }, 200));

app.on(["GET", "POST"], "/auth/*", (c) => createAuth(c.env).handler(c.req.raw));

app.doc("/openapi.json", {
  openapi: "3.1.0",
  info: { title: "Trace API", version: "0.0.0" },
});

export type AppType = typeof routes;

export default {
  fetch: routes.fetch,
  async scheduled() {
    // Cron jobs dispatch from here.
  },
} satisfies ExportedHandler<Bindings>;
