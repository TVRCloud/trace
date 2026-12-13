import type { D1Database } from "@cloudflare/workers-types";
import { categories } from "@trace/db";
import { CATEGORIES_MAX, type Category, type UpdateCategoryInput } from "@trace/shared/categories";
import type { createCategorySchema } from "@trace/shared/categories-schemas";
import { and, asc, count, eq, isNull, max } from "drizzle-orm";
import type { z } from "zod";
import { createDb } from "../../lib/db";
import { alreadyApplied, isUniqueError } from "../../lib/saves";
import { ensureUserSetup } from "../../lib/user-setup";

// Categories (issue #19). Scoped by user; archived ones stay for history and
// leave the pickers. Names are unique per kind among live rows (database index).

type Row = typeof categories.$inferSelect;
export type CategoriesError = "NOT_FOUND" | "NAME_TAKEN" | "LIMIT" | "ID_TAKEN" | "CONFLICT" | "INCOME_BUCKET";
export type Result<T> = { ok: true; value: T; created?: boolean } | { ok: false; error: CategoriesError; current?: Category };

export function toCategory(row: Row): Category {
  return {
    id: row.id,
    kind: row.kind,
    name: row.name,
    icon: row.icon ?? "tag",
    color: row.color ?? "graphite",
    bucket: row.bucket ?? null,
    sortOrder: row.sortOrder,
    archivedAt: row.archivedAt ?? null,
    updatedAt: row.updatedAt,
  };
}

export async function listCategories(d1: D1Database, userId: string): Promise<Category[]> {
  const read = () =>
    createDb(d1)
      .select()
      .from(categories)
      .where(and(eq(categories.userId, userId), isNull(categories.deletedAt)))
      .orderBy(asc(categories.kind), asc(categories.sortOrder), asc(categories.name));
  const rows = await read();
  if (rows.length) return rows.map(toCategory);
  // Categories are only archived, never deleted: none at all means a person from before categories (or a seed that
  // failed). Seed once; every later read is the plain list (a GET does not write, performance rule 7).
  await ensureUserSetup(d1, userId);
  return (await read()).map(toCategory);
}

async function findCategory(d1: D1Database, userId: string, id: string) {
  return createDb(d1)
    .select()
    .from(categories)
    .where(and(eq(categories.id, id), eq(categories.userId, userId), isNull(categories.deletedAt)))
    .get();
}

/** A create whose id is already used: yours comes back (a retry), anyone else's is refused. */
async function existingById(d1: D1Database, userId: string, id: string): Promise<Result<Category> | null> {
  const existing = await createDb(d1).select().from(categories).where(eq(categories.id, id)).get();
  if (!existing) return null;
  return existing.userId === userId ? { ok: true, value: toCategory(existing) } : { ok: false, error: "ID_TAKEN" };
}

export async function createCategory(d1: D1Database, userId: string, input: z.output<typeof createCategorySchema>): Promise<Result<Category>> {
  const db = createDb(d1);
  const known = await existingById(d1, userId, input.id);
  if (known) return known;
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
    if (!isUniqueError(e)) throw e;
    // The same save raced in (same id: ADR 0032), or another category has this name.
    return (await existingById(d1, userId, input.id)) ?? { ok: false, error: "NAME_TAKEN" };
  }
}

/** Rename, recolour, archive. With `base` (the updatedAt it was edited from) a change since is a CONFLICT (ADR 0032). */
export async function updateCategory(d1: D1Database, userId: string, id: string, input: UpdateCategoryInput, base?: number): Promise<Result<Category>> {
  const current = await findCategory(d1, userId, id);
  if (!current) return { ok: false, error: "NOT_FOUND" };
  if (base !== undefined && current.updatedAt !== base) return staleOrSame(input, current);
  // Only spending categories sit in needs, wants or savings (ADR 0036); the kind never changes.
  if (input.bucket && current.kind !== "expense") return { ok: false, error: "INCOME_BUCKET" };
  const { archived, ...fields } = input;
  try {
    const [row] = await createDb(d1)
      .update(categories)
      .set({
        ...fields,
        ...(archived === undefined ? {} : { archivedAt: archived ? (current.archivedAt ?? Date.now()) : null }),
        updatedAt: Date.now(),
      })
      // With a base the check is part of the UPDATE (ADR 0032), so two devices cannot both pass it.
      .where(and(eq(categories.id, id), eq(categories.userId, userId), isNull(categories.deletedAt), base === undefined ? undefined : eq(categories.updatedAt, base)))
      .returning();
    if (row) return { ok: true, value: toCategory(row) };
  } catch (e) {
    if (isUniqueError(e)) return { ok: false, error: "NAME_TAKEN" };
    throw e;
  }
  // Changed (or deleted) between the read and the write.
  const now = await findCategory(d1, userId, id);
  return now ? staleOrSame(input, now) : { ok: false, error: "NOT_FOUND" };
}

/** A based edit on a changed category: a CONFLICT with the row as it is now, unless it already holds this edit (a retry). */
function staleOrSame(input: UpdateCategoryInput, row: Row): Result<Category> {
  const now = toCategory(row);
  return alreadyApplied(input, { ...now, archived: now.archivedAt !== null }) ? { ok: true, value: now } : { ok: false, error: "CONFLICT", current: now };
}
