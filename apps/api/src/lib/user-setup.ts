import type { D1Database } from "@cloudflare/workers-types";
import { categories, userSettings } from "@trace/db";
import { DEFAULT_CATEGORIES } from "@trace/shared/categories";
import { DEFAULT_SETTINGS } from "@trace/shared/settings";
import { createDb } from "./db";

/**
 * Makes a person's settings row and default categories, once. Runs after
 * sign-up and again (as a no-op) when settings or categories are read, so
 * people who signed up before these existed get them too. The settings row is
 * the marker: categories are only seeded when it was just created.
 */
export async function ensureUserSetup(d1: D1Database, userId: string): Promise<void> {
  const db = createDb(d1);
  const created = await db
    .insert(userSettings)
    .values({ userId, ...DEFAULT_SETTINGS })
    .onConflictDoNothing()
    .run();
  if (!created.meta.changes) return;
  await db.insert(categories).values(
    DEFAULT_CATEGORIES.map((c, i) => ({ userId, kind: c.kind, name: c.name, icon: c.icon, color: c.color, sortOrder: i })),
  );
}
