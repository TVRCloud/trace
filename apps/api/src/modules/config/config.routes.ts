import { createRoute, z } from "@hono/zod-openapi";
import { createRouter } from "../../lib/router";
import { ConfigSchema, readAppConfig } from "../../lib/app-config";

// App controls (ADR 0020): everyone reads GET /config. Admins change them through modules/admin (ADR 0021).

const getConfig = createRoute({
  method: "get",
  path: "/config",
  summary: "App controls for every client (public, cached 60 s)",
  responses: {
    200: { description: "Current values, defaults filled in", content: { "application/json": { schema: z.object({ config: ConfigSchema }) } } },
  },
});

export const configRoutes = createRouter().openapi(getConfig, async (c) => {
  const { config } = await readAppConfig(c.env.DB);
  c.header("cache-control", "public, max-age=60");
  return c.json({ config }, 200);
});
