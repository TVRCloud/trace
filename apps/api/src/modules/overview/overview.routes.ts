import { createRoute, z } from "@hono/zod-openapi";
import { planSummarySchema } from "@trace/shared/money-plan-schemas";
import { errorResponses } from "../../lib/errors";
import { createRouter } from "../../lib/router";
import { type AuthVariables, requireAuth } from "../../lib/session";
import { getOverview } from "./overview.service";

// Overview (issue #21): this week and month, spending by category, the
// latest transactions and the review count, in one request.

const Day = z.object({ date: z.string(), spent: z.number(), future: z.boolean() });
const Period = z.object({ from: z.string(), spent: z.number(), income: z.number(), previousSpent: z.number(), days: z.array(Day) });

const Limit = z.object({ limit: z.number(), spent: z.number(), left: z.number() }).nullable();

const OverviewSchema = z
  .object({
    today: z.string().openapi({ description: "Today in your time zone" }),
    week: Period,
    month: Period.extend({ usualDay: z.number() }),
    byCategory: z.array(z.object({ categoryId: z.string(), spent: z.number() })),
    recent: z.array(z.record(z.string(), z.unknown())),
    budgets: z.object({ count: z.number(), limit: z.number(), spent: z.number() }).openapi({ description: "This month's active budgets in total" }),
    limits: z.object({ daily: Limit, weekly: Limit }).openapi({ description: "Daily and weekly spend limits with what is spent and left (null when not set)" }),
    reviewCount: z.number(),
    plan: planSummarySchema.nullable().openapi({ description: "Left to spend this month (ADR 0036); null when there is no figure yet" }),
    accounts: z.array(z.record(z.string(), z.unknown())).openapi({ description: "Every live account with its balance, as GET /api/accounts returns them" }),
    billsDue: z.number().openapi({ description: "Bills due today or earlier, or in the next 3 days (at most 20)" }),
    weekStartsOn: z.number().openapi({ description: "First day of the week from Settings (0 Sunday)" }),
    hasUnread: z.boolean().openapi({ description: "Whether any notification is unread, for the bell's dot (ADR 0038)" }),
  })
  .openapi("Overview");

const get = createRoute({
  method: "get",
  path: "/overview",
  summary: "Everything the Overview screen shows, in one request",
  responses: { 200: { description: "Overview", content: { "application/json": { schema: OverviewSchema } } }, ...errorResponses(401) },
});

const router = createRouter<AuthVariables>();
router.use("/overview", requireAuth());

export const overviewRoutes = router.openapi(get, async (c) => c.json(await getOverview(c.env.DB, c.var.user.id), 200));
