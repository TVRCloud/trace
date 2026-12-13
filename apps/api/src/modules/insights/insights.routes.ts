import { createRoute, z } from "@hono/zod-openapi";
import { ErrorCode } from "@trace/shared";
import { weeklySplitSchema } from "@trace/shared/money-plan-schemas";
import { DEFAULT_TRENDS_MONTHS } from "@trace/shared/trends";
import { trendsSchema } from "@trace/shared/trends-schemas";
import { errorBody, errorResponses } from "../../lib/errors";
import { createRouter } from "../../lib/router";
import { type AuthVariables, requireAuth } from "../../lib/session";
import { getWeeklyReview } from "./insights.service";
import { getTrends } from "./trends.service";

// Insights (issue #42): the weekly review, and Trends (ADR 0036 v2). More read-only summaries join it later (analytics, ADR 0029).

const WeeklyReviewSchema = z
  .object({
    from: z.string().openapi({ description: "First day of the week (your week start)" }),
    to: z.string().openapi({ description: "Last day counted: the week's last day, or today while it runs" }),
    running: z.boolean(),
    spent: z.number(),
    income: z.number(),
    previousSpent: z.number().openapi({ description: "Spent in the week before, over the same number of days" }),
    topCategories: z.array(z.object({ categoryId: z.string().nullable(), spent: z.number() })),
    biggest: z.array(
      z.object({ id: z.string(), payee: z.string().nullable(), categoryId: z.string().nullable(), amount: z.number(), localDate: z.string() }),
    ),
    daysOverLimit: z.number().nullable().openapi({ description: "Days over the daily limit; null when none is set" }),
    budgetsNearLimit: z.array(z.object({ categoryId: z.string(), spent: z.number(), limit: z.number(), over: z.boolean() })),
    split: weeklySplitSchema.nullable().openapi({ description: "Needs and wants this week, wants share of take-home this month; null when the split is off (ADR 0036)" }),
  })
  .openapi("WeeklyReview");

const weekly = createRoute({
  method: "get",
  path: "/insights/weekly",
  summary: "The review of one week: spent, income, change from the week before, top categories, biggest payments, days over the limit",
  request: { query: z.object({ week: z.string().regex(/^\d{4}-\d{2}-\d{2}$/, "Use a date like 2026-12-07.").optional() }) },
  responses: { 200: { description: "Weekly review", content: { "application/json": { schema: WeeklyReviewSchema } } }, ...errorResponses(400, 401) },
});

const TrendsSchema = trendsSchema.openapi("Trends");

const trends = createRoute({
  method: "get",
  path: "/insights/trends",
  summary: "Trends: income, spent (needs, wants, not sorted) and saved for the last 6 or 12 months, the usual per category and the top payees",
  request: {
    query: z.object({
      months: z.enum(["6", "12"], "Use 6 or 12.").default(String(DEFAULT_TRENDS_MONTHS) as "6").openapi({ description: "How many months to show (default 6)" }),
      period: z
        .string()
        .regex(/^\d{4}-(0[1-9]|1[0-2])$/, "Use a month like 2026-12.")
        .optional()
        .openapi({ example: "2026-12", description: "The month the category table and payees are for; defaults to the current one and must be one of the months shown" }),
    }),
  },
  responses: { 200: { description: "Trends", content: { "application/json": { schema: TrendsSchema } } }, ...errorResponses(400, 401) },
});

const router = createRouter<AuthVariables>();
router.use("/insights/*", requireAuth());

export const insightsRoutes = router
  .openapi(weekly, async (c) => {
    const review = await getWeeklyReview(c.env.DB, c.var.user.id, c.req.valid("query").week);
    return review ? c.json(review, 200) : c.json(errorBody(ErrorCode.VALIDATION_ERROR, "That week has not started yet."), 400);
  })
  .openapi(trends, async (c) => {
    const { months, period } = c.req.valid("query");
    const result = await getTrends(c.env.DB, c.var.user.id, Number(months), period);
    return result ? c.json(result, 200) : c.json(errorBody(ErrorCode.VALIDATION_ERROR, "That month is not one of the months shown."), 400);
  });
