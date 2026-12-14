import { createRoute, z } from "@hono/zod-openapi";
import { requirePermission } from "../../lib/admin";
import { errorResponses } from "../../lib/errors";
import { createRouter } from "../../lib/router";
import { adminDashboard } from "./admin-dashboard.service";
import { adminQueue } from "./admin-queue.service";

// The admin dashboard and the push queue (ADR 0021, ADR 0038). Both are reads: they write nothing, not even an activity log
// row. requireAdmin comes from adminRoutes (mounted first, it covers every /admin/* path); each route names its permission.
// The access test finds both through the OpenAPI document and runs them signed out and as a plain user.

const json = <T extends z.ZodType>(schema: T) => ({ content: { "application/json": { schema } } });
const day = z.object({ date: z.string().openapi({ example: "2026-12-14" }), count: z.number() });

const dashboard = createRoute({
  method: "get",
  path: "/admin/dashboard",
  summary: "The admin overview in one call: people, phones, notifications, unmatched messages, last control change (audit.read)",
  description:
    "Series are zero-filled UTC days, oldest first (30 for sign-ups, 14 for notifications). `unmatched.messagesLast14` is always empty: the outlines keep a running count, not a count per day.",
  responses: {
    200: {
      description: "The numbers",
      ...json(
        z.object({
          people: z.object({ total: z.number(), newLast7: z.number(), signupsLast30: z.array(day) }),
          push: z.object({ devices: z.number(), peopleWithPush: z.number() }),
          notifications: z.object({ sentLast14: z.array(z.object({ date: z.string(), sent: z.number(), inboxOnly: z.number() })), pending: z.number() }),
          unmatched: z.object({ shapes: z.number(), messagesLast14: z.array(day) }),
          lastConfigChange: z.object({ at: z.number(), by: z.object({ id: z.string(), name: z.string(), email: z.string() }).nullable() }).nullable(),
        }),
      ),
    },
    ...errorResponses(401, 403),
  },
});

const queue = createRoute({
  method: "get",
  path: "/admin/notifications/queue",
  summary: "Pushes waiting to go, grouped, and why (notifications.send)",
  description:
    "Built from pending rows only. A group is one announcement or one automatic kind, one reason and one minute. Automatic alerts show only the kind's plain name, never a row's title or body. `counts` count waiting rows over the whole queue; `groups` are the 50 soonest.",
  responses: {
    200: {
      description: "The queue",
      ...json(
        z.object({
          lastPushAt: z.number().nullable(),
          counts: z.object({ quietHours: z.number(), dailyCap: z.number(), retrying: z.number(), dueNow: z.number() }),
          nextAt: z.number().nullable(),
          groups: z.array(
            z.object({
              key: z.string(),
              kind: z.enum(["bill_due", "budget_near", "budget_over", "review_digest", "weekly_recap", "announcement"]),
              label: z.string(),
              announcementId: z.string().nullable(),
              reason: z.enum(["quiet_hours", "daily_cap", "retry", "due"]),
              people: z.number(),
              deliverAt: z.number(),
            }),
          ),
        }),
      ),
    },
    ...errorResponses(401, 403),
  },
});

const router = createRouter();
router.on("GET", "/admin/dashboard", requirePermission("audit.read"));
router.on("GET", "/admin/notifications/queue", requirePermission("notifications.send"));

export const adminDashboardRoutes = router
  .openapi(dashboard, async (c) => c.json(await adminDashboard(c.env.DB), 200))
  .openapi(queue, async (c) => c.json(await adminQueue(c.env.DB), 200));
