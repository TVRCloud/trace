import { z } from "zod";
import { ACCOUNT_COLORS } from "./accounts";
import { BUCKET_INCOME_MESSAGE, CATEGORY_ICONS, CATEGORY_KINDS, CATEGORY_NAME_MAX } from "./categories";
import { bucketSchema } from "./money-plan-schemas";

// The category request shapes (zod). The defaults and rules live in categories.ts, which the web app imports
// eagerly; keep zod out of that file so it stays out of the entry chunk.

const name = z.string().trim().min(1, "Give the category a name.").max(CATEGORY_NAME_MAX, `Keep it under ${CATEGORY_NAME_MAX} characters.`);

export const createCategorySchema = z
  .object({
    id: z.uuid(),
    kind: z.enum(CATEGORY_KINDS),
    name,
    icon: z.enum(CATEGORY_ICONS).default("tag"),
    color: z.enum(ACCOUNT_COLORS).default("graphite"),
    /** Need, want or savings (ADR 0036); null is "not sorted". Spending categories only. */
    bucket: bucketSchema.nullable().default(null),
  })
  .refine((c) => c.kind === "expense" || c.bucket === null, { message: BUCKET_INCOME_MESSAGE, path: ["bucket"] });
export type CreateCategoryInput = z.input<typeof createCategorySchema>;

export const updateCategorySchema = z
  .object({ name, icon: z.enum(CATEGORY_ICONS), color: z.enum(ACCOUNT_COLORS), archived: z.boolean(), bucket: bucketSchema.nullable() })
  .partial()
  .refine((v) => Object.keys(v).length > 0, "Send at least one change.");
export type UpdateCategoryInput = z.infer<typeof updateCategorySchema>;
