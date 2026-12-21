import { createRoute, z } from "@hono/zod-openapi";
import { ErrorCode } from "@trace/shared";
import { PUSH_NOTES } from "@trace/shared/notifications";
import { createAnnouncementSchema, previewAnnouncementSchema } from "@trace/shared/notifications-schemas";
import { limitAdminPreview, limitAnnouncements, requirePermission, requireSameOrigin } from "../../lib/admin";
import { errorBody, errorResponses } from "../../lib/errors";
import { idempotent } from "../../lib/idempotency";
import { createRouter } from "../../lib/router";
import { previewAnnouncement } from "./admin-announcement-preview.service";
import { log } from "../../lib/telemetry/log";
import { currentContext } from "../../lib/telemetry/request-context";
import { PEOPLE_CURSOR, announcementAudience, getAnnouncement, listAnnouncements, pushAnnouncementNow, sendAnnouncement } from "./admin-announcements.service";

// Admin announcements (ADR 0038, release 2): a message from the Trace team into people's inboxes (and their phones,
// through the same push step as every alert). All routes need the `notifications.send` permission; sending also needs
// our origin and the hourly limit, and is written to the activity log in the same batch (title, audience and count, never the body).

const json = <T extends z.ZodType>(schema: T) => ({ content: { "application/json": { schema } } });

const ItemSchema = z
  .object({
    id: z.string(),
    title: z.string(),
    body: z.string(),
    link: z.string().nullable(),
    audience: z.enum(["all", "users"]),
    urgent: z.boolean().openapi({ description: "Sent ignoring quiet hours" }),
    recipients: z.number(),
    status: z.enum(["delivered", "waiting", "inbox_only", "partly"]).openapi({ description: "delivered: nothing waits and a phone got it; waiting: nothing sent yet; partly: some sent, some wait; inbox_only: nothing waits and no phone got it" }),
    readCount: z.number().openapi({ description: "How many of the recipients have read it" }),
    createdAt: z.number(),
    createdBy: z.object({ id: z.string(), name: z.string(), email: z.string() }).nullable(),
  })
  .openapi("Announcement");

const create = createRoute({
  method: "post",
  path: "/admin/announcements",
  summary: "Send an announcement to everyone, or to the listed people (notifications.send, our origin, 10 an hour)",
  description:
    "One row in each recipient's inbox (kind `announcement`), pushed to Android like any alert. People who switched announcements off, and ids that do not exist, are left out; `recipients` is how many got it. `urgent: true` (default false) makes the push ignore quiet hours; the switch and the daily cap still apply. An `Idempotency-Key` makes a retry answer the first 201 again (422 `IDEMPOTENCY_KEY_REUSED` for a different request, 503 `IDEMPOTENCY_IN_PROGRESS` while the first try runs).",
  request: { body: json(createAnnouncementSchema) },
  responses: { 201: { description: "Sent", ...json(z.object({ id: z.string(), recipients: z.number() })) }, ...errorResponses(400, 401, 403, 422, 429, 503) },
});

const list = createRoute({
  method: "get",
  path: "/admin/announcements",
  summary: "What was sent, newest first, 20 a page (notifications.send)",
  request: { query: z.object({ cursor: z.string().max(200).optional() }) },
  responses: { 200: { description: "A page", ...json(z.object({ items: z.array(ItemSchema), nextCursor: z.string().nullable() })) }, ...errorResponses(400, 401, 403) },
});

const audience = createRoute({
  method: "get",
  path: "/admin/announcements/audience",
  summary: "How many people a send-to-everyone would reach now (notifications.send)",
  responses: { 200: { description: "The count", ...json(z.object({ all: z.number() })) }, ...errorResponses(401, 403) },
});

const PersonSchema = z.object({
  userId: z.string(),
  name: z.string(),
  email: z.string(),
  phone: z.enum(["sent", "waiting", "inbox_only"]),
  note: z.enum(PUSH_NOTES).nullable(),
  pushedAt: z.number().nullable(),
  readAt: z.number().nullable(),
  deliverAt: z.number().nullable(),
});

const detail = createRoute({
  method: "get",
  path: "/admin/announcements/{id}",
  summary: "One announcement: its funnel and who got it, 50 people a page (notifications.send)",
  description:
    "`funnel`: recipients, sentToPhone (pushed), waiting (still queued), inboxOnly (skipped or failed: in the inbox only) and read. `people` are in the order they were made; `phone` is `sent`, `waiting` or `inbox_only`, `note` says why a row is held or was left to the inbox, `deliverAt` is when a waiting one may go. Writes nothing, no activity log row.",
  request: { params: z.object({ id: z.string().max(100) }), query: z.object({ cursor: z.string().regex(PEOPLE_CURSOR).optional() }) },
  responses: {
    200: {
      description: "The announcement and a page of people",
      ...json(
        z.object({
          announcement: z.object({
            id: z.string(),
            title: z.string(),
            body: z.string(),
            link: z.string().nullable(),
            audience: z.enum(["all", "users"]),
            urgent: z.boolean(),
            recipients: z.number(),
            createdAt: z.number(),
            createdBy: z.object({ id: z.string(), name: z.string(), email: z.string() }).nullable(),
          }),
          funnel: z.object({ recipients: z.number(), sentToPhone: z.number(), waiting: z.number(), inboxOnly: z.number(), read: z.number() }),
          people: z.array(PersonSchema),
          nextCursor: z.string().nullable(),
        }),
      ),
    },
    ...errorResponses(400, 401, 403, 404),
  },
});

const preview = createRoute({
  method: "post",
  path: "/admin/announcements/preview",
  summary: "Who a send would reach, and what would hold it, without sending (notifications.send, our origin, 300 an hour)",
  description:
    "Same rules as a send: people who switched announcements off, and ids that do not exist, are left out; `withPhone` have a live device; `inQuietHours` (0 when `urgent`) is people with a phone inside their own quiet hours now; `overCap` is people with a phone who already had 4 pushes today in their own day (the first two overlap). `instant` is people who get it now (neither quiet nor over the cap); `summaryOnly` is over-cap people who get today's N-new summary now instead. Writes nothing, no activity log row.",
  request: { body: json(previewAnnouncementSchema) },
  responses: {
    200: { description: "The numbers", ...json(z.object({ recipients: z.number(), withPhone: z.number(), inboxOnly: z.number(), inQuietHours: z.number(), overCap: z.number(), instant: z.number(), summaryOnly: z.number() })) },
    ...errorResponses(400, 401, 403, 429),
  },
});

const router = createRouter();
// No requireAdmin here: adminRoutes (mounted first in index.ts) puts it on every /admin/* path, these included. The d1 test
// signs in as nobody and as a plain user on all three routes to prove deny-by-default holds.
router.on("GET", "/admin/announcements", requirePermission("notifications.send"));
router.on("GET", "/admin/announcements/audience", requirePermission("notifications.send"));
router.on("GET", "/admin/announcements/:id", requirePermission("notifications.send"));
router.on("POST", "/admin/announcements/preview", requirePermission("notifications.send"), requireSameOrigin, limitAdminPreview, idempotent);
// idempotent before the hourly cap: a send that landed and used the last slot still answers its retry with the stored 201.
router.on("POST", "/admin/announcements", requirePermission("notifications.send"), requireSameOrigin, idempotent, limitAnnouncements);

export const adminAnnouncementsRoutes = router
  .openapi(create, async (c) => {
    const input = c.req.valid("json");
    const actor = currentContext()?.userId ?? null;
    const { id, recipients } = await sendAnnouncement(c.env.DB, input, actor, currentContext()?.requestId ?? null);
    log("info", "admin.announcement_sent", { audience: input.audience, recipients });
    // Push it now, after the answer: the response never waits for Google. What this does not handle waits for the minute run.
    const pushed = pushAnnouncementNow(c.env.DB, c.env, id);
    try {
      c.executionCtx.waitUntil(pushed);
    } catch {
      // No execution context (not a Worker request): the push has already started.
    }
    return c.json({ id, recipients }, 201);
  })
  .openapi(list, async (c) => {
    const page = await listAnnouncements(c.env.DB, c.req.valid("query").cursor);
    if (!page) return c.json(errorBody(ErrorCode.VALIDATION_ERROR, "Some details are missing or not valid.", [{ path: "cursor", message: "That page marker is not valid." }]), 400);
    return c.json(page, 200);
  })
  .openapi(audience, async (c) => c.json({ all: await announcementAudience(c.env.DB) }, 200))
  .openapi(preview, async (c) => c.json(await previewAnnouncement(c.env.DB, c.req.valid("json")), 200))
  .openapi(detail, async (c) => {
    const { id } = c.req.valid("param");
    const found = await getAnnouncement(c.env.DB, id, c.req.valid("query").cursor);
    return found ? c.json(found, 200) : c.json(errorBody(ErrorCode.NOT_FOUND, "There's no announcement with that id."), 404);
  });
