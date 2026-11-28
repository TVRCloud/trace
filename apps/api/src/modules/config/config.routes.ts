import { createRoute, z } from "@hono/zod-openapi";
import { APP_CONTROLS, ErrorCode, isAppControlKey, parseAppControlValue } from "@trace/shared";
import { requireAdmin } from "../../lib/admin";
import { errorBody, errorResponses } from "../../lib/errors";
import { createRouter } from "../../lib/router";
import { log } from "../../lib/telemetry/log";
import { currentContext } from "../../lib/telemetry/request-context";
import { readAppConfig, writeAppControl } from "./config.service";

// App controls (ADR 0020). Everyone reads GET /config; only admins (user role "admin") read the details and change values.

const ConfigSchema = z
  .object({
    auth_look: z.enum(APP_CONTROLS.auth_look.schema.options),
    screenshots_allowed: z.boolean(),
  })
  .openapi("AppConfig");

const MetaSchema = z.record(z.string(), z.object({ updatedAt: z.number(), updatedBy: z.string().nullable() }));

const getConfig = createRoute({
  method: "get",
  path: "/config",
  summary: "App controls for every client (public, cached 60 s)",
  responses: {
    200: { description: "Current values, defaults filled in", content: { "application/json": { schema: z.object({ config: ConfigSchema }) } } },
  },
});

const getAdminConfig = createRoute({
  method: "get",
  path: "/admin/config",
  summary: "App controls with who changed each and when (admins only)",
  responses: {
    200: { description: "Values and change history", content: { "application/json": { schema: z.object({ config: ConfigSchema, meta: MetaSchema }) } } },
    ...errorResponses(401, 403),
  },
});

const putAdminConfig = createRoute({
  method: "put",
  path: "/admin/config/{key}",
  summary: "Change one app control (admins only)",
  request: {
    params: z.object({ key: z.string().openapi({ example: "auth_look" }) }),
    body: { content: { "application/json": { schema: z.object({ value: z.unknown().openapi({ example: "sheet" }) }) } } },
  },
  responses: {
    200: {
      description: "Saved",
      content: { "application/json": { schema: z.object({ key: z.string(), value: z.unknown(), updatedAt: z.number() }) } },
    },
    ...errorResponses(400, 401, 403, 404),
  },
});

const router = createRouter();
router.use("/admin/*", requireAdmin);

export const configRoutes = router
  .openapi(getConfig, async (c) => {
    const { config } = await readAppConfig(c.env.DB);
    c.header("cache-control", "public, max-age=60");
    return c.json({ config }, 200);
  })
  .openapi(getAdminConfig, async (c) => {
    const result = await readAppConfig(c.env.DB);
    c.header("cache-control", "no-store");
    return c.json(result, 200);
  })
  .openapi(putAdminConfig, async (c) => {
    const { key } = c.req.valid("param");
    if (!isAppControlKey(key)) return c.json(errorBody(ErrorCode.NOT_FOUND, "There's no app control with that name."), 404);
    const parsed = parseAppControlValue(key, c.req.valid("json").value);
    if (!parsed.success) {
      return c.json(
        errorBody(ErrorCode.VALIDATION_ERROR, "Some details are missing or not valid.", [{ path: "value", message: "That value isn't one of the options." }]),
        400,
      );
    }
    const { updatedAt } = await writeAppControl(c.env.DB, key, parsed.data, currentContext()?.userId);
    log("info", "admin.config_change", { control: key, setting: parsed.data });
    return c.json({ key, value: parsed.data, updatedAt }, 200);
  });
