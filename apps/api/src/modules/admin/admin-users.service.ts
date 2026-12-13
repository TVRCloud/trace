import { session, user } from "@trace/db";
import type { D1Database } from "@cloudflare/workers-types";
import { and, desc, eq, lt, max, or, sql } from "drizzle-orm";
import { createDb } from "../../lib/db";

export type AdminUserRow = {
  id: string;
  name: string;
  email: string;
  role: string;
  emailVerified: boolean;
  createdAt: number;
  /** Latest session activity (Unix ms), or null if never signed in since sessions were kept. */
  lastActiveAt: number | null;
};

/** Escapes LIKE wildcards so a search for "a_b" matches literally. */
export function likePattern(query: string): string {
  return `%${query.toLowerCase().replace(/[\\%_]/g, (c) => `\\${c}`)}%`;
}

/**
 * Users newest first, `limit` at a time; `before` (created_at, Unix ms)
 * continues from the previous page; `q` searches name and email.
 * Account and money data are never part of this list.
 */
export async function listUsers(
  d1: D1Database,
  options: { limit: number; before?: number | undefined; beforeId?: string | undefined; q?: string | undefined },
): Promise<{ users: AdminUserRow[]; nextBefore: number | null; nextBeforeId: string | null; total: number }> {
  const db = createDb(d1);
  const search = options.q?.trim()
    ? or(sql`lower(${user.email}) like ${likePattern(options.q.trim())} escape '\\'`, sql`lower(${user.name}) like ${likePattern(options.q.trim())} escape '\\'`)
    : undefined;
  // The sort key is (created_at, id): people who joined in the same millisecond never skip or repeat across pages.
  const when = options.before ? new Date(options.before) : undefined;
  const page = when ? (options.beforeId ? or(lt(user.createdAt, when), and(eq(user.createdAt, when), lt(user.id, options.beforeId))) : lt(user.createdAt, when)) : undefined;

  const rows = await db
    .select({
      id: user.id,
      name: user.name,
      email: user.email,
      role: user.role,
      emailVerified: user.emailVerified,
      createdAt: user.createdAt,
      lastActiveAt: max(session.updatedAt),
    })
    .from(user)
    .leftJoin(session, eq(session.userId, user.id))
    .where(and(search, page))
    .groupBy(user.id)
    .orderBy(desc(user.createdAt), desc(user.id))
    .limit(options.limit + 1)
    .all();
  const [{ n }] = (await db.select({ n: sql<number>`count(*)` }).from(user).where(search).all()) as [{ n: number }];

  const users = rows.slice(0, options.limit).map((r) => ({
    id: r.id,
    name: r.name,
    email: r.email,
    role: r.role,
    emailVerified: r.emailVerified,
    createdAt: r.createdAt.getTime(),
    lastActiveAt: r.lastActiveAt ? new Date(r.lastActiveAt as unknown as number | Date).getTime() : null,
  }));
  const last = users.at(-1);
  const more = rows.length > options.limit && last;
  return { users, nextBefore: more ? last.createdAt : null, nextBeforeId: more ? last.id : null, total: n };
}
