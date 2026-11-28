import { createRoute, z } from "@hono/zod-openapi";
import { createRouter } from "../../lib/router";

const health = createRoute({
  method: "get",
  path: "/health",
  responses: {
    200: {
      description: "Service is up",
      content: { "application/json": { schema: z.object({ ok: z.boolean() }) } },
    },
  },
});

export const healthRoutes = createRouter().openapi(health, (c) => c.json({ ok: true }, 200));
