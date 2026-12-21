import { createRoute, z } from "@hono/zod-openapi";
import { ErrorCode } from "@trace/shared";
import { ACCOUNT_COLORS } from "@trace/shared/accounts";
import { BUCKET_INCOME_MESSAGE, CATEGORY_ICONS, CATEGORY_KINDS } from "@trace/shared/categories";
import { createCategorySchema, updateCategorySchema } from "@trace/shared/categories-schemas";
import { BUCKETS, setBucketsSchema } from "@trace/shared/money-plan-schemas";
import { errorBody, errorResponses } from "../../lib/errors";
import { idempotent } from "../../lib/idempotency";
import { rejectCrossOrigin } from "../../lib/origin";
import { limitWrites } from "../../lib/rate-limit";
import { createRouter } from "../../lib/router";
import { BASE_HEADER, badBaseBody, baseHeaderDoc, conflictBody, conflictResponse, parseBase } from "../../lib/saves";
import { type AuthVariables, requireAuth } from "../../lib/session";
import { setBuckets } from "./categories.buckets";
import { type CategoriesError, createCategory, listCategories, updateCategory } from "./categories.service";

// Categories (issue #19): defaults made at sign-up, then add, rename,
// recolour and archive. No delete: transactions keep pointing at them.

const CategorySchema = z
  .object({
    id: z.string(),
    kind: z.enum(CATEGORY_KINDS),
    name: z.string(),
    icon: z.enum(CATEGORY_ICONS),
    color: z.enum(ACCOUNT_COLORS),
    bucket: z.enum(BUCKETS).nullable().optional().openapi({ description: "need, want or savings; null is not sorted (ADR 0036). Always sent" }),
    sortOrder: z.number(),
    archivedAt: z.number().nullable(),
    updatedAt: z.number().optional().openapi({ description: "Last change (Unix ms); send back as X-Base-Updated-At" }),
  })
  .openapi("Category");

const json = <T extends z.ZodType>(schema: T) => ({ content: { "application/json": { schema } } });

const list = createRoute({
  method: "get",
  path: "/categories",
  summary: "Your categories, archived ones included",
  responses: { 200: { description: "Categories", ...json(z.object({ categories: z.array(CategorySchema) })) }, ...errorResponses(401) },
});

const create = createRoute({
  method: "post",
  path: "/categories",
  summary: "Add a category. The app makes the id, so retrying returns the same one",
  request: { body: json(createCategorySchema) },
  responses: {
    201: { description: "Created", ...json(CategorySchema) },
    200: { description: "Already created by an earlier try", ...json(CategorySchema) },
    ...errorResponses(400, 401, 403, 409, 429),
  },
});

const update = createRoute({
  method: "patch",
  path: "/categories/{id}",
  summary: "Rename, recolour, change the icon or bucket, archive or restore a category",
  description: baseHeaderDoc,
  request: { params: z.object({ id: z.uuid() }), body: json(updateCategorySchema) },
  responses: { 200: { description: "Saved", ...json(CategorySchema) }, ...errorResponses(400, 401, 403, 404, 429), ...conflictResponse(CategorySchema) },
});

const buckets = createRoute({
  method: "put",
  path: "/categories/buckets",
  summary: "Plan setup: save many buckets at once, and optionally add the Investments and EMI categories (one write)",
  description:
    "Only your live spending categories whose bucket changes are written; other ids are ignored. `addDefaults` skips a name you already have. Returns every category as it now is (ADR 0036).",
  request: { body: json(setBucketsSchema) },
  responses: { 200: { description: "Saved", ...json(z.object({ categories: z.array(CategorySchema) })) }, ...errorResponses(400, 401, 403, 429) },
});

const MESSAGES: Record<CategoriesError, { code: string; message: string }> = {
  NOT_FOUND: { code: ErrorCode.NOT_FOUND, message: "That category doesn't exist." },
  NAME_TAKEN: { code: ErrorCode.CONFLICT, message: "You already have a category with that name." },
  LIMIT: { code: ErrorCode.LIMIT_REACHED, message: "You've reached 200 categories. Archive one to add another." },
  ID_TAKEN: { code: ErrorCode.CONFLICT, message: "Something went wrong saving this category. Please try again." },
  CONFLICT: { code: ErrorCode.CONFLICT, message: "This was changed on another device." },
  INCOME_BUCKET: { code: ErrorCode.VALIDATION_ERROR, message: BUCKET_INCOME_MESSAGE },
};

const router = createRouter<AuthVariables>();
router.use("/categories", requireAuth(), rejectCrossOrigin);
router.use("/categories/*", requireAuth(), rejectCrossOrigin, limitWrites("write"), idempotent);

export const categoriesRoutes = router
  .openapi(list, async (c) => c.json({ categories: await listCategories(c.env.DB, c.var.user.id) }, 200))
  .openapi(create, async (c) => {
    const result = await createCategory(c.env.DB, c.var.user.id, c.req.valid("json"));
    if (!result.ok) return c.json(errorBody(MESSAGES[result.error].code, MESSAGES[result.error].message), 409);
    return c.json(result.value, result.created ? 201 : 200);
  })
  .openapi(update, async (c) => {
    const base = parseBase(c.req.header(BASE_HEADER));
    if (base === null) return c.json(badBaseBody, 400);
    const result = await updateCategory(c.env.DB, c.var.user.id, c.req.valid("param").id, c.req.valid("json"), base);
    if (!result.ok) {
      if (result.current) return c.json(conflictBody(result.current), 409);
      const { code, message } = MESSAGES[result.error];
      if (result.error === "INCOME_BUCKET") return c.json(errorBody(code, message, [{ path: "bucket", message }]), 400);
      return result.error === "NOT_FOUND" ? c.json(errorBody(code, message), 404) : c.json(errorBody(code, message), 409);
    }
    return c.json(result.value, 200);
  })
  .openapi(buckets, async (c) => c.json({ categories: await setBuckets(c.env.DB, c.var.user.id, c.req.valid("json")) }, 200));
