import { createRoute, z } from "@hono/zod-openapi";
import { ErrorCode } from "@trace/shared";
import { splitSchema } from "@trace/shared/money-plan-schemas";
import { CURRENCIES } from "@trace/shared/settings";
import { updateSettingsSchema } from "@trace/shared/settings-schemas";
import { errorBody, errorResponses } from "../../lib/errors";
import { idempotent } from "../../lib/idempotency";
import { rejectCrossOrigin } from "../../lib/origin";
import { BASE_HEADER, badBaseBody, baseHeaderDoc, conflictBody, conflictResponse, parseBase } from "../../lib/saves";
import { limitWrites } from "../../lib/rate-limit";
import { createRouter } from "../../lib/router";
import { type AuthVariables, requireAuth } from "../../lib/session";
import { getSettings, updateSettings } from "./settings.service";

// Your preferences (issue #17): base currency, time zone, week start.

const SettingsSchema = z
  .object({
    baseCurrency: z.enum(CURRENCIES),
    timezone: z.string(),
    weekStartsOn: z.number(),
    dailyLimit: z.number().nullable().openapi({ description: "Daily spend limit in paise, or null" }),
    weeklyLimit: z.number().nullable().openapi({ description: "Weekly spend limit in paise, or null" }),
    monthlyIncome: z.number().nullable().openapi({ description: "Take-home pay a month in paise, or null (the plan uses the 3-month average). ADR 0036" }),
    split: splitSchema.nullable().openapi({ description: "Needs / wants / savings in whole percents adding up to 100, or null when off" }),
    currencyLocked: z.boolean().openapi({ description: "True once any money is in the app: the currency can't change" }),
    updatedAt: z.number().openapi({ description: "Unix ms of the last change; send it as X-Base-Updated-At on the next edit" }),
  })
  .openapi("Settings");

const json = <T extends z.ZodType>(schema: T) => ({ content: { "application/json": { schema } } });

const get = createRoute({
  method: "get",
  path: "/settings",
  summary: "Your settings (made with defaults the first time)",
  responses: { 200: { description: "Settings", ...json(SettingsSchema) }, ...errorResponses(401) },
});

const patch = createRoute({
  method: "patch",
  path: "/settings",
  summary: "Change currency, time zone, week start, the daily and weekly spend limits, take-home pay or the split (null clears one)",
  description: baseHeaderDoc,
  request: { body: json(updateSettingsSchema) },
  responses: {
    200: { description: "Saved", ...json(SettingsSchema) },
    ...errorResponses(400, 401, 403, 429),
    ...conflictResponse(SettingsSchema),
  },
});

const router = createRouter<AuthVariables>();
router.use("/settings", requireAuth(), rejectCrossOrigin, limitWrites("write"), idempotent);

export const settingsRoutes = router
  .openapi(get, async (c) => c.json(await getSettings(c.env.DB, c.var.user.id), 200))
  .openapi(patch, async (c) => {
    const base = parseBase(c.req.header(BASE_HEADER));
    if (base === null) return c.json(badBaseBody, 400);
    const result = await updateSettings(c.env.DB, c.var.user.id, c.req.valid("json"), base);
    if (!result.ok) {
      if (result.error === "CONFLICT") return c.json(conflictBody(result.current), 409);
      return c.json(errorBody(ErrorCode.CONFLICT, "Your currency is fixed once you have money in the app."), 409);
    }
    return c.json(result.value, 200);
  });
