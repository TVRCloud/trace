import { createRoute, z } from "@hono/zod-openapi";
import { ErrorCode } from "@trace/shared";
import { createAnnouncementSchema } from "@trace/shared/notifications-schemas";
import { limitAnnouncements, requirePermission, requireSameOrigin } from "../../lib/admin";
import { errorBody, errorResponses } from "../../lib/errors";
import { createRouter } from "../../lib/router";
import { log } from "../../lib/telemetry/log";
import { currentContext } from "../../lib/telemetry/request-context";
import { announcementAudience, listAnnouncements, pushAnnouncementNow, sendAnnouncement } from "./admin-announcements.service";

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
    recipients: z.number(),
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
    "One row in each recipient's inbox (kind `announcement`), pushed to Android like any alert. People who switched announcements off, and ids that do not exist, are left out; `recipients` is how many got it. `urgent: true` (default false) makes the push ignore quiet hours; the switch and the daily cap still apply.",
  request: { body: json(createAnnouncementSchema) },
  responses: { 201: { description: "Sent", ...json(z.object({ id: z.string(), recipients: z.number() })) }, ...errorResponses(400, 401, 403, 429) },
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

const router = createRouter();
// No requireAdmin here: adminRoutes (mounted first in index.ts) puts it on every /admin/* path, these included. The d1 test
// signs in as nobody and as a plain user on all three routes to prove deny-by-default holds.
router.on("GET", "/admin/announcements", requirePermission("notifications.send"));
router.on("GET", "/admin/announcements/audience", requirePermission("notifications.send"));
router.on("POST", "/admin/announcements", requirePermission("notifications.send"), requireSameOrigin, limitAnnouncements);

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
  .openapi(audience, async (c) => c.json({ all: await announcementAudience(c.env.DB) }, 200));
