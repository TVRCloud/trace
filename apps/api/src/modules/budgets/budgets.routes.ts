import { createRoute, z } from "@hono/zod-openapi";
import { ErrorCode } from "@trace/shared";
import { createBudgetSchema, updateBudgetSchema } from "@trace/shared/budgets";
import { errorBody, errorResponses } from "../../lib/errors";
import { rejectCrossOrigin } from "../../lib/origin";
import { limitWrites } from "../../lib/rate-limit";
import { createRouter } from "../../lib/router";
import { BASE_HEADER, badBaseBody, baseHeaderDoc, conflictBody, conflictResponse, parseBase } from "../../lib/saves";
import { type AuthVariables, requireAuth } from "../../lib/session";
import { type BudgetError, createBudget, deleteBudget, listBudgets, updateBudget } from "./budgets.service";

// Budgets (issue #22): a monthly limit per spending category.

export const BudgetSchema = z
  .object({
    id: z.string(),
    categoryId: z.string(),
    month: z.string(),
    amount: z.number(),
    alertPercent: z.number(),
    rollover: z.boolean(),
    active: z.boolean(),
    carried: z.number().openapi({ description: "Left over from last month (rollover)" }),
    limit: z.number().openapi({ description: "amount + carried" }),
    spent: z.number(),
    updatedAt: z.number().optional().openapi({ description: "Last change (Unix ms); send back as X-Base-Updated-At" }),
  })
  .openapi("Budget");

const json = <T extends z.ZodType>(schema: T) => ({ content: { "application/json": { schema } } });

const list = createRoute({
  method: "get",
  path: "/budgets",
  summary: "A month's budgets with what's spent",
  request: { query: z.object({ month: z.string().regex(/^\d{4}-\d{2}$/).openapi({ example: "2026-11" }) }) },
  responses: { 200: { description: "Budgets", ...json(z.object({ month: z.string(), budgets: z.array(BudgetSchema) })) }, ...errorResponses(400, 401) },
});

const create = createRoute({
  method: "post",
  path: "/budgets",
  summary: "Add a budget. Sending the id of a deleted budget restores it (Undo)",
  request: { body: json(createBudgetSchema) },
  responses: {
    201: { description: "Created", ...json(BudgetSchema) },
    200: { description: "Already there, or restored", ...json(BudgetSchema) },
    ...errorResponses(400, 401, 403, 409, 429),
  },
});

const update = createRoute({
  method: "patch",
  path: "/budgets/{id}",
  summary: "Change the limit, warning level, rollover or pause",
  description: baseHeaderDoc,
  request: { params: z.object({ id: z.uuid() }), body: json(updateBudgetSchema) },
  responses: { 200: { description: "Saved", ...json(BudgetSchema) }, ...errorResponses(400, 401, 403, 404, 429), ...conflictResponse(BudgetSchema) },
});

const remove = createRoute({
  method: "delete",
  path: "/budgets/{id}",
  summary: "Delete a budget (Undo: create it again with the same id). Deleting it again is a success",
  request: { params: z.object({ id: z.uuid() }) },
  responses: { 200: { description: "Deleted", ...json(z.object({ id: z.string() })) }, ...errorResponses(400, 401, 403, 404, 429) },
});

const MESSAGES: Record<BudgetError, { status: 400 | 404 | 409; code: string; message: string }> = {
  NOT_FOUND: { status: 404, code: ErrorCode.NOT_FOUND, message: "That budget doesn't exist." },
  EXISTS: { status: 409, code: ErrorCode.CONFLICT, message: "There is already a budget for this category this month." },
  BAD_CATEGORY: { status: 400, code: ErrorCode.VALIDATION_ERROR, message: "Pick a spending category." },
  ID_TAKEN: { status: 409, code: ErrorCode.CONFLICT, message: "Something went wrong saving this budget. Please try again." },
  CONFLICT: { status: 409, code: ErrorCode.CONFLICT, message: "This was changed on another device." },
};

const router = createRouter<AuthVariables>();
router.use("/budgets", requireAuth(), rejectCrossOrigin);
router.use("/budgets/*", requireAuth(), rejectCrossOrigin, limitWrites("write"));

export const budgetsRoutes = router
  .openapi(list, async (c) => c.json(await listBudgets(c.env.DB, c.var.user.id, c.req.valid("query").month), 200))
  .openapi(create, async (c) => {
    const result = await createBudget(c.env.DB, c.var.user.id, c.req.valid("json"));
    if (!result.ok) {
      const m = MESSAGES[result.error];
      if (m.status === 400) return c.json(errorBody(m.code, m.message, [{ path: "categoryId", message: m.message }]), 400);
      return c.json(errorBody(m.code, m.message), 409);
    }
    return c.json(result.value, result.created ? 201 : 200);
  })
  .openapi(update, async (c) => {
    const base = parseBase(c.req.header(BASE_HEADER));
    if (base === null) return c.json(badBaseBody, 400);
    const result = await updateBudget(c.env.DB, c.var.user.id, c.req.valid("param").id, c.req.valid("json"), base);
    if (result.ok) return c.json(result.value, 200);
    if (result.current) return c.json(conflictBody(result.current), 409);
    return c.json(errorBody(ErrorCode.NOT_FOUND, MESSAGES.NOT_FOUND.message), 404);
  })
  .openapi(remove, async (c) => {
    const { id } = c.req.valid("param");
    const result = await deleteBudget(c.env.DB, c.var.user.id, id);
    return result.ok ? c.json({ id }, 200) : c.json(errorBody(ErrorCode.NOT_FOUND, MESSAGES.NOT_FOUND.message), 404);
  });
