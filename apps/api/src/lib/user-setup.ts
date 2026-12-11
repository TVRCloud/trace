import type { D1Database } from "@cloudflare/workers-types";
import { categories, userSettings } from "@trace/db";
import { DEFAULT_CATEGORIES } from "@trace/shared/categories";
import { DEFAULT_SETTINGS } from "@trace/shared/settings";
import { eq } from "drizzle-orm";
import { createDb } from "./db";

/** D1 allows 100 bound values in one statement; a category row binds 13 of them. */
export const CATEGORY_COLUMNS = 13;
export const MAX_BOUND_VALUES = 100;
export const SEED_ROWS_PER_INSERT = Math.floor(MAX_BOUND_VALUES / CATEGORY_COLUMNS);

/** Splits rows into groups small enough for one D1 insert. */
export function chunk<T>(rows: readonly T[], size: number): T[][] {
  const out: T[][] = [];
  for (let i = 0; i < rows.length; i += size) out.push(rows.slice(i, i + size));
  return out;
}

/**
 * Makes a person's settings row and default categories, once. Runs after
 * sign-up and again (as a cheap check) when settings or categories are read,
 * so people who signed up before these existed get them too.
 *
 * Categories are seeded when the settings row was just created, or when the
 * person has no category rows at all (a seed that failed half-way, or an
 * account from before categories). Categories are only ever archived, never
 * deleted, so "no rows" always means "never seeded". The unique name index
 * makes a repeated or racing seed harmless (`onConflictDoNothing`), and the
 * inserts go in one batch, so the seed lands whole or not at all.
 */
export async function ensureUserSetup(d1: D1Database, userId: string): Promise<void> {
  const db = createDb(d1);
  const created = await db
    .insert(userSettings)
    .values({ userId, ...DEFAULT_SETTINGS })
    .onConflictDoNothing()
    .run();
  if (!created.meta.changes) {
    const any = await db.select({ id: categories.id }).from(categories).where(eq(categories.userId, userId)).limit(1);
    if (any.length) return;
  }
  const rows = DEFAULT_CATEGORIES.map((c, i) => ({ userId, kind: c.kind, name: c.name, icon: c.icon, color: c.color, bucket: c.bucket, sortOrder: i }));
  const [first, ...rest] = chunk(rows, SEED_ROWS_PER_INSERT).map((part) => db.insert(categories).values(part).onConflictDoNothing());
  if (first) await db.batch([first, ...rest]);
}
