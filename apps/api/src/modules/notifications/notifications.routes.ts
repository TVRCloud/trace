import { createRoute, z } from "@hono/zod-openapi";
import { ErrorCode } from "@trace/shared";
import { NOTIFICATION_KINDS, PUSH_NOT_CONFIGURED, PUSH_UNAVAILABLE } from "@trace/shared/notifications";
import { listNotificationsSchema, registerEndpointSchema, updateNotificationSettingsSchema } from "@trace/shared/notifications-schemas";
import { errorBody, errorResponses } from "../../lib/errors";
import { idempotent } from "../../lib/idempotency";
import { rejectCrossOrigin } from "../../lib/origin";
import { limitWrites } from "../../lib/rate-limit";
import { createRouter } from "../../lib/router";
import { BASE_HEADER, badBaseBody, baseHeaderDoc, conflictBody, conflictResponse, parseBase } from "../../lib/saves";
import { type AuthVariables, requireAuth } from "../../lib/session";
import { registerEndpoint, removeSessionEndpoints } from "./notifications.endpoints";
import { sendTestPush } from "./notifications.test-push";
import {
  getNotificationSettings,
  hasUnread,
  listNotifications,
  markAllRead,
  markRead,
  removeNotification,
  updateNotificationSettings,
} from "./notifications.service";

// Notifications (ADR 0038, release 1): the inbox and its settings. The rows are made by the cron, never by a request.

const NotificationSchema = z
  .object({
    id: z.string(),
    kind: z.enum(NOTIFICATION_KINDS),
    title: z.string().openapi({ description: "Never holds an amount" }),
    body: z.string().openapi({ description: "Never holds an amount" }),
    link: z.string().openapi({ description: "An app route the tap opens (/recurring, /plan, /review, /weekly-review); an unknown route opens Overview" }),
    data: z.record(z.string(), z.unknown()).nullable().openapi({ description: "The facts behind it, amounts in paise; shapes per kind in packages/shared/src/notifications.ts" }),
    createdAt: z.number(),
    readAt: z.number().nullable().openapi({ description: "Unix ms when read, or null while unread" }),
  })
  .openapi("Notification");

const SettingsSchema = z
  .object({
    enabled: z.object(Object.fromEntries(NOTIFICATION_KINDS.map((k) => [k, z.boolean()])) as Record<(typeof NOTIFICATION_KINDS)[number], z.ZodBoolean>),
    quietStart: z.number().openapi({ description: "Minutes after midnight in your time zone (used by push)" }),
    quietEnd: z.number(),
    showAmounts: z.boolean().openapi({ description: "Whether a push may show amounts" }),
    updatedAt: z.number().openapi({ description: "Unix ms of the last change, 0 before the first save; send it as X-Base-Updated-At on the next edit" }),
  })
  .openapi("NotificationSettings");

const json = <T extends z.ZodType>(schema: T) => ({ content: { "application/json": { schema } } });
const idParam = z.object({ id: z.uuid() });

const list = createRoute({
  method: "get",
  path: "/notifications",
  summary: "Your inbox, newest first, one page at a time (keyset cursor)",
  request: { query: listNotificationsSchema },
  responses: {
    200: { description: "A page", ...json(z.object({ items: z.array(NotificationSchema), nextCursor: z.string().nullable() })) },
    ...errorResponses(400, 401),
  },
});

const unread = createRoute({
  method: "get",
  path: "/notifications/unread",
  summary: "Whether anything is unread (for the bell's dot)",
  responses: { 200: { description: "The flag", ...json(z.object({ hasUnread: z.boolean() })) }, ...errorResponses(401) },
});

const readAll = createRoute({
  method: "post",
  path: "/notifications/read-all",
  summary: "Mark everything read",
  responses: { 200: { description: "How many changed", ...json(z.object({ marked: z.number() })) }, ...errorResponses(401, 403, 429) },
});

const read = createRoute({
  method: "post",
  path: "/notifications/{id}/read",
  summary: "Mark one read. Reading it again returns it as it is",
  request: { params: idParam },
  responses: { 200: { description: "The notification", ...json(NotificationSchema) }, ...errorResponses(400, 401, 403, 404, 429) },
});

const remove = createRoute({
  method: "delete",
  path: "/notifications/{id}",
  summary: "Delete one. Deleting it again is a success",
  request: { params: idParam },
  responses: { 204: { description: "Deleted" }, ...errorResponses(400, 401, 403, 404, 429) },
});

const getSettings = createRoute({
  method: "get",
  path: "/notifications/settings",
  summary: "Your notification settings (the defaults until you change one)",
  responses: { 200: { description: "Settings", ...json(SettingsSchema) }, ...errorResponses(401) },
});

const patchSettings = createRoute({
  method: "patch",
  path: "/notifications/settings",
  summary: "Switch kinds on or off, set quiet hours, or allow amounts in push",
  description: baseHeaderDoc,
  request: { body: json(updateNotificationSettingsSchema) },
  responses: {
    200: { description: "Saved", ...json(SettingsSchema) },
    ...errorResponses(400, 401, 403, 429),
    ...conflictResponse(SettingsSchema),
  },
});

const putEndpoint = createRoute({
  method: "put",
  path: "/notifications/endpoints",
  summary: "Register or refresh this device for push (Android, FCM). Idempotent; ties the token to this session",
  description: "A token already registered by someone else moves to you. 10 an hour. The token is never returned.",
  request: { body: json(registerEndpointSchema) },
  responses: { 204: { description: "Registered" }, ...errorResponses(400, 401, 403, 429) },
});

const deleteEndpoint = createRoute({
  method: "delete",
  path: "/notifications/endpoints/current",
  summary: "Remove this session's push devices (sign-out, or push turned off). Removing none is a success",
  responses: { 204: { description: "Removed" }, ...errorResponses(401, 403, 429) },
});

const testPush = createRoute({
  method: "post",
  path: "/notifications/test",
  summary: "Send \"Notifications work\" to your devices now. Makes no inbox row. 3 an hour",
  description: "`devices` is how many are registered, `sent` how many Google accepted. 503 PUSH_NOT_CONFIGURED when the server has no FCM credentials, PUSH_UNAVAILABLE when Google could not be reached.",
  responses: {
    200: { description: "Sent", ...json(z.object({ devices: z.number(), sent: z.number() })) },
    ...errorResponses(401, 403, 429, 503),
  },
});

const notFound = () => errorBody(ErrorCode.NOT_FOUND, "That notification doesn't exist.");

const router = createRouter<AuthVariables>();
router.use("/notifications", requireAuth(), rejectCrossOrigin);
// "/notifications/*" also matches "/notifications": the limiter goes here only, so a write counts once.
router.use("/notifications/*", requireAuth(), rejectCrossOrigin, limitWrites("write"), idempotent);
// Tighter limits for the two push writes that cost something (they run after the general one above).
router.on("PUT", "/notifications/endpoints", limitWrites("pushRegister"));
router.on("POST", "/notifications/test", limitWrites("pushTest"));

export const notificationsRoutes = router
  .openapi(list, async (c) => {
    const page = await listNotifications(c.env.DB, c.var.user.id, c.req.valid("query").cursor);
    if (!page) return c.json(errorBody(ErrorCode.VALIDATION_ERROR, "Some details are missing or not valid.", [{ path: "cursor", message: "That page marker is not valid." }]), 400);
    return c.json(page, 200);
  })
  .openapi(unread, async (c) => c.json({ hasUnread: await hasUnread(c.env.DB, c.var.user.id) }, 200))
  .openapi(readAll, async (c) => c.json({ marked: await markAllRead(c.env.DB, c.var.user.id) }, 200))
  .openapi(read, async (c) => {
    const row = await markRead(c.env.DB, c.var.user.id, c.req.valid("param").id);
    return row ? c.json(row, 200) : c.json(notFound(), 404);
  })
  .openapi(remove, async (c) => ((await removeNotification(c.env.DB, c.var.user.id, c.req.valid("param").id)) ? c.body(null, 204) : c.json(notFound(), 404)))
  .openapi(getSettings, async (c) => c.json(await getNotificationSettings(c.env.DB, c.var.user.id), 200))
  .openapi(patchSettings, async (c) => {
    const base = parseBase(c.req.header(BASE_HEADER));
    if (base === null) return c.json(badBaseBody, 400);
    const result = await updateNotificationSettings(c.env.DB, c.var.user.id, c.req.valid("json"), base);
    return result.ok ? c.json(result.value, 200) : c.json(conflictBody(result.current), 409);
  })
  .openapi(putEndpoint, async (c) => {
    try {
      await registerEndpoint(c.env.DB, c.var.user.id, c.var.session.id, c.req.valid("json"));
    } catch (error) {
      // The session was revoked or signed out a moment ago (the cookie cache still passed): the foreign key refuses it.
      if (error instanceof Error && /foreign key/i.test(`${error.message} ${String(error.cause ?? "")}`)) {
        return c.json(errorBody(ErrorCode.UNAUTHORIZED, "Please sign in."), 401);
      }
      throw error;
    }
    return c.body(null, 204);
  })
  .openapi(deleteEndpoint, async (c) => {
    await removeSessionEndpoints(c.env.DB, c.var.user.id, c.var.session.id);
    return c.body(null, 204);
  })
  .openapi(testPush, async (c) => {
    const result = await sendTestPush(c.env.DB, c.env, c.var.user.id);
    if (result.status === "not_configured") return c.json(errorBody(PUSH_NOT_CONFIGURED, "Push isn't set up on the server yet."), 503);
    if (result.status === "unavailable") return c.json(errorBody(PUSH_UNAVAILABLE, "Couldn't reach Google's push service. Try again later."), 503);
    return c.json({ devices: result.devices, sent: result.sent }, 200);
  });
