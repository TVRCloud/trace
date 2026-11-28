import { OpenAPIHono, createRoute, z } from "@hono/zod-openapi";
import { cors } from "hono/cors";
import { createAuth } from "./auth";
import type { Bindings } from "./env";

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

const app = new OpenAPIHono<{ Bindings: Bindings }>();

// Middleware runs in registration order, so CORS goes before every route.
app.use("*", (c, next) =>
  cors({ origin: c.env.WEB_ORIGIN, credentials: true, maxAge: 86400 })(c, next),
);

const routes = app.openapi(healthRoute, (c) => c.json({ ok: true }, 200));

app.on(["GET", "POST"], "/api/auth/*", (c) => createAuth(c.env).handler(c.req.raw));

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
