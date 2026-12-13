import { z } from "@hono/zod-openapi";

// A budget as the API returns it, in the OpenAPI document. Used by the budgets and plan routes.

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
