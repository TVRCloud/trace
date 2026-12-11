import { createRoute, z } from "@hono/zod-openapi";
import { planCoreSchema } from "@trace/shared/money-plan-schemas";
import { errorResponses } from "../../lib/errors";
import { createRouter } from "../../lib/router";
import { type AuthVariables, requireAuth } from "../../lib/session";
import { BudgetSchema } from "../budgets/budgets.routes";
import { loadPlan } from "./plan.service";

// The money plan (ADR 0036): the Plan screen's one request. Left to spend, per day, the needs / wants / savings
// split, bills still due, needs budgets held back, card dues (information only), confidence, and the month's
// budgets (the same shape as GET /api/budgets, with the ADR 0035 fill on the current month).

const PlanSchema = planCoreSchema
  .extend({ budgets: z.object({ month: z.string(), budgets: z.array(BudgetSchema) }) })
  .openapi("MoneyPlan");

const get = createRoute({
  method: "get",
  path: "/plan",
  summary: "The month's money plan: left to spend, per day, the split and the breakdown, with that month's budgets",
  request: {
    query: z.object({
      month: z
        .string()
        .regex(/^\d{4}-(0[1-9]|1[0-2])$/, "Use a month like 2026-12.")
        .optional()
        .openapi({ example: "2026-12", description: "Defaults to your current month (your time zone)" }),
    }),
  },
  responses: { 200: { description: "Plan", content: { "application/json": { schema: PlanSchema } } }, ...errorResponses(400, 401) },
});

const router = createRouter<AuthVariables>();
router.use("/plan", requireAuth());

export const planRoutes = router.openapi(get, async (c) => {
  const { plan } = await loadPlan(c.env.DB, c.var.user.id, { month: c.req.valid("query").month, average: "always" });
  return c.json(plan, 200);
});
