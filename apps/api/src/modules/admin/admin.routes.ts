import { createRoute, z } from "@hono/zod-openapi";
import { ADMIN_PERMISSIONS, ErrorCode, isAppControlKey, parseAppControlValue, permissionsFor } from "@trace/shared";
import { limitAdminWrites, recordAudit, requireAdmin, requirePermission, requireSameOrigin, requireStepUp, stepUpUntil } from "../../lib/admin";
import { ConfigSchema, readAppConfig, writeAppControl } from "../../lib/app-config";
import { errorBody, errorResponses } from "../../lib/errors";
import { createRouter } from "../../lib/router";
import { log } from "../../lib/telemetry/log";
import { currentContext } from "../../lib/telemetry/request-context";
import { listUsers } from "./admin-users.service";
import { listAudit } from "./admin.service";

// The admin area's API (ADR 0021). Every route sits behind requireAdmin
// (deny by default) and names its permission; changes also need our origin,
// a recent password confirmation and the write limit. The access test
// (admin.access.test.ts) runs every route signed out and as a plain user.

const MetaSchema = z.record(z.string(), z.object({ updatedAt: z.number(), updatedBy: z.string().nullable() }));

const getMe = createRoute({
  method: "get",
  path: "/admin/me",
  summary: "Who you are in the admin area: role, permissions, and until when changes are confirmed",
  responses: {
    200: {
      description: "The admin's access",
      content: {
        "application/json": {
          schema: z.object({ userId: z.string(), role: z.string(), permissions: z.array(z.enum(ADMIN_PERMISSIONS)), stepUpUntil: z.number().nullable() }),
        },
      },
    },
    ...errorResponses(401, 403),
  },
});

const getConfig = createRoute({
  method: "get",
  path: "/admin/config",
  summary: "App controls with who changed each and when (config.read)",
  responses: {
    200: { description: "Values and change history", content: { "application/json": { schema: z.object({ config: ConfigSchema, meta: MetaSchema }) } } },
    ...errorResponses(401, 403),
  },
});

const putConfig = createRoute({
  method: "put",
  path: "/admin/config/{key}",
  summary: "Change one app control (config.write, our origin, confirmed password)",
  request: {
    params: z.object({ key: z.string().openapi({ example: "auth_look" }) }),
    body: {
      content: {
        "application/json": {
          schema: z.object({
            value: z.unknown().openapi({ example: "sheet" }),
            expectedUpdatedAt: z.number().nullable().openapi({ description: "updatedAt you last saw (null if never changed); 409 if it has changed since" }),
          }),
        },
      },
    },
  },
  responses: {
    200: { description: "Saved", content: { "application/json": { schema: z.object({ key: z.string(), value: z.unknown(), updatedAt: z.number() }) } } },
    ...errorResponses(400, 401, 403, 404, 409, 428, 429),
  },
});

const getAudit = createRoute({
  method: "get",
  path: "/admin/audit",
  summary: "The admin activity log, newest first (audit.read)",
  request: {
    query: z.object({
      limit: z.coerce.number().int().min(1).max(100).default(50),
      before: z.coerce.number().int().positive().optional().openapi({ description: "nextBefore from the previous page" }),
    }),
  },
  responses: {
    200: {
      description: "One page of entries",
      content: {
        "application/json": {
          schema: z.object({
            entries: z.array(
              z.object({
                id: z.string(),
                action: z.string(),
                target: z.string().nullable(),
                before: z.unknown(),
                after: z.unknown(),
                actor: z.object({ id: z.string(), name: z.string() }).nullable(),
                requestId: z.string().nullable(),
                createdAt: z.number(),
              }),
            ),
            nextBefore: z.number().nullable(),
          }),
        },
      },
    },
    ...errorResponses(400, 401, 403),
  },
});

const getUsers = createRoute({
  method: "get",
  path: "/admin/users",
  summary: "Every user: name, email, role, joined, last active (users.read). No account or money data.",
  request: {
    query: z.object({
      limit: z.coerce.number().int().min(1).max(100).default(50),
      before: z.coerce.number().int().positive().optional().openapi({ description: "nextBefore from the previous page" }),
      q: z.string().trim().max(100).optional().openapi({ description: "Search name or email" }),
    }),
  },
  responses: {
    200: {
      description: "One page of users, newest first, and how many match",
      content: {
        "application/json": {
          schema: z.object({
            users: z.array(
              z.object({
                id: z.string(),
                name: z.string(),
                email: z.string(),
                role: z.string(),
                emailVerified: z.boolean(),
                createdAt: z.number(),
                lastActiveAt: z.number().nullable(),
              }),
            ),
            nextBefore: z.number().nullable(),
            total: z.number(),
          }),
        },
      },
    },
    ...errorResponses(400, 401, 403, 428),
  },
});

const router = createRouter();
router.use("/admin/*", requireAdmin);
router.on("GET", "/admin/config", requirePermission("config.read"));
router.on("PUT", "/admin/config/*", requirePermission("config.write"), requireSameOrigin, requireStepUp, limitAdminWrites);
router.on("GET", "/admin/audit", requirePermission("audit.read"));
// Everyone's email: the permission, a password confirmed in the last 10
// minutes, and a permanent activity-log row for every view.
router.on("GET", "/admin/users", requirePermission("users.read"), requireStepUp);

export const adminRoutes = router
  .openapi(getMe, async (c) => {
    const ctx = currentContext()!;
    return c.json(
      { userId: ctx.userId!, role: ctx.role ?? "user", permissions: permissionsFor(ctx.role), stepUpUntil: await stepUpUntil(c.env, ctx.sessionId!) },
      200,
    );
  })
  .openapi(getConfig, async (c) => c.json(await readAppConfig(c.env.DB), 200))
  .openapi(putConfig, async (c) => {
    const { key } = c.req.valid("param");
    if (!isAppControlKey(key)) return c.json(errorBody(ErrorCode.NOT_FOUND, "There's no app control with that name."), 404);
    const body = c.req.valid("json");
    const parsed = parseAppControlValue(key, body.value);
    if (!parsed.success) {
      return c.json(
        errorBody(ErrorCode.VALIDATION_ERROR, "Some details are missing or not valid.", [{ path: "value", message: "That value isn't one of the options." }]),
        400,
      );
    }
    const { config, meta } = await readAppConfig(c.env.DB);
    const current = meta[key]?.updatedAt ?? null;
    if (current !== body.expectedUpdatedAt) {
      return c.json(errorBody(ErrorCode.CONFLICT, "Someone changed this since you opened it. Reload to see the latest value."), 409);
    }
    const { updatedAt } = await writeAppControl(c.env.DB, key, parsed.data, currentContext()?.userId);
    await recordAudit(c.env, { action: "config.change", target: key, before: config[key], after: parsed.data });
    log("info", "admin.config_change", { control: key, setting: parsed.data });
    return c.json({ key, value: parsed.data, updatedAt }, 200);
  })
  .openapi(getAudit, async (c) => c.json(await listAudit(c.env.DB, c.req.valid("query")), 200))
  .openapi(getUsers, async (c) => {
    const query = c.req.valid("query");
    // Recorded permanently (who, when), without the search text.
    await recordAudit(c.env, { action: "users.view", after: { searched: !!query.q, page: query.before ? "more" : "first" } });
    log("info", "admin.users_list", { searched: !!query.q });
    return c.json(await listUsers(c.env.DB, query), 200);
  });
