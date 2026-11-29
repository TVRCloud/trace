import type { D1Database } from "@cloudflare/workers-types";
import { categories } from "@trace/db";
import { CATEGORIES_MAX, type Category, type UpdateCategoryInput, type createCategorySchema } from "@trace/shared/categories";
import { and, asc, count, eq, isNull, max } from "drizzle-orm";
import type { z } from "zod";
import { createDb } from "../../lib/db";
import { ensureUserSetup } from "../../lib/user-setup";

// Categories (issue #19). Scoped by user; archived ones stay for history and
// leave the pickers. Names are unique per kind among live rows (database index).

type Row = typeof categories.$inferSelect;
export type CategoriesError = "NOT_FOUND" | "NAME_TAKEN" | "LIMIT" | "ID_TAKEN";
export type Result<T> = { ok: true; value: T; created?: boolean } | { ok: false; error: CategoriesError };

export function toCategory(row: Row): Category {
  return {
    id: row.id,
    kind: row.kind,
    name: row.name,
    icon: row.icon ?? "tag",
    color: row.color ?? "graphite",
    sortOrder: row.sortOrder,
    archivedAt: row.archivedAt ?? null,
  };
}

const isUniqueError = (e: unknown) => e instanceof Error && /UNIQUE constraint failed/i.test(`${e.message} ${String(e.cause ?? "")}`);

export async function listCategories(d1: D1Database, userId: string): Promise<Category[]> {
  await ensureUserSetup(d1, userId);
  const rows = await createDb(d1)
    .select()
    .from(categories)
    .where(and(eq(categories.userId, userId), isNull(categories.deletedAt)))
    .orderBy(asc(categories.kind), asc(categories.sortOrder), asc(categories.name));
  return rows.map(toCategory);
}

async function findCategory(d1: D1Database, userId: string, id: string) {
  return createDb(d1)
    .select()
    .from(categories)
    .where(and(eq(categories.id, id), eq(categories.userId, userId), isNull(categories.deletedAt)))
    .get();
}

export async function createCategory(d1: D1Database, userId: string, input: z.output<typeof createCategorySchema>): Promise<Result<Category>> {
  const db = createDb(d1);
  const existing = await db.select().from(categories).where(eq(categories.id, input.id)).get();
  if (existing) return existing.userId === userId ? { ok: true, value: toCategory(existing) } : { ok: false, error: "ID_TAKEN" };
  const stats = await db
    .select({ n: count(), last: max(categories.sortOrder) })
    .from(categories)
    .where(and(eq(categories.userId, userId), isNull(categories.deletedAt)))
    .get();
  if ((stats?.n ?? 0) >= CATEGORIES_MAX) return { ok: false, error: "LIMIT" };
  try {
    const [row] = await db
      .insert(categories)
      .values({ ...input, userId, sortOrder: (stats?.last ?? -1) + 1 })
      .returning();
    return { ok: true, value: toCategory(row!), created: true };
  } catch (e) {
    if (isUniqueError(e)) return { ok: false, error: "NAME_TAKEN" };
    throw e;
  }
}

export async function updateCategory(d1: D1Database, userId: string, id: string, input: UpdateCategoryInput): Promise<Result<Category>> {
  const current = await findCategory(d1, userId, id);
  if (!current) return { ok: false, error: "NOT_FOUND" };
  const { archived, ...fields } = input;
  try {
    const [row] = await createDb(d1)
      .update(categories)
      .set({
        ...fields,
        ...(archived === undefined ? {} : { archivedAt: archived ? (current.archivedAt ?? Date.now()) : null }),
        updatedAt: Date.now(),
      })
      .where(and(eq(categories.id, id), eq(categories.userId, userId)))
      .returning();
    return { ok: true, value: toCategory(row!) };
  } catch (e) {
    if (isUniqueError(e)) return { ok: false, error: "NAME_TAKEN" };
    throw e;
  }
}
