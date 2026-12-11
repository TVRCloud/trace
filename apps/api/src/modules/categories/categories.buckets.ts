import type { D1Database } from "@cloudflare/workers-types";
import { categories } from "@trace/db";
import { type Category, DEFAULT_CATEGORIES, PLAN_DEFAULT_NAMES } from "@trace/shared/categories";
import type { Bucket, setBucketsSchema } from "@trace/shared/money-plan-schemas";
import { and, asc, eq, inArray, isNull, sql } from "drizzle-orm";
import type { z } from "zod";
import { createDb } from "../../lib/db";
import { chunk } from "../../lib/user-setup";
import { toCategory } from "./categories.service";

// The plan setup's category list (ADR 0036): many buckets and the optional new defaults in one write batch.

/** Ids per UPDATE: with the user id, kind, bucket (twice) and the time it stays under D1's 100 bound values. */
const IDS_PER_UPDATE = 80;

/**
 * Saves many buckets at once, one UPDATE per bucket (chunked), touching only live spending categories of this person
 * whose bucket changes; other ids (unknown, another person's, income) are ignored, like reordering accounts.
 * `addDefaults` adds Investments (savings) and EMI (need) at the end of the list unless a category of that name
 * exists (archived ones included: the unique name index). One batch, then the whole list as it now is.
 */
export async function setBuckets(d1: D1Database, userId: string, input: z.output<typeof setBucketsSchema>): Promise<Category[]> {
  const db = createDb(d1);
  const now = Date.now();
  const byBucket = new Map<Bucket | null, string[]>();
  for (const item of input.items) byBucket.set(item.bucket, [...(byBucket.get(item.bucket) ?? []), item.id]);
  const updates = [...byBucket].flatMap(([bucket, ids]) =>
    chunk(ids, IDS_PER_UPDATE).map((part) =>
      db
        .update(categories)
        .set({ bucket, updatedAt: now })
        .where(
          and(
            eq(categories.userId, userId),
            eq(categories.kind, "expense"),
            isNull(categories.deletedAt),
            inArray(categories.id, part),
            sql`${categories.bucket} is not ${bucket}`,
          ),
        ),
    ),
  );
  const inserts = input.addDefaults.map((key) => {
    const c = DEFAULT_CATEGORIES.find((d) => d.name === PLAN_DEFAULT_NAMES[key])!;
    return db
      .insert(categories)
      .values({
        userId,
        kind: c.kind,
        name: c.name,
        icon: c.icon,
        color: c.color,
        bucket: c.bucket,
        sortOrder: sql`(select coalesce(max(sort_order), -1) + 1 from categories where user_id = ${userId})`,
      })
      .onConflictDoNothing();
  });
  const list = db
    .select()
    .from(categories)
    .where(and(eq(categories.userId, userId), isNull(categories.deletedAt)))
    .orderBy(asc(categories.kind), asc(categories.sortOrder), asc(categories.name));
  const done = (await db.batch([...updates, ...inserts, list] as unknown as Parameters<typeof db.batch>[0])) as readonly unknown[];
  return (done.at(-1) as (typeof categories.$inferSelect)[]).map(toCategory);
}
