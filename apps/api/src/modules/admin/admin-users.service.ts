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
  options: { limit: number; before?: number; q?: string },
): Promise<{ users: AdminUserRow[]; nextBefore: number | null; total: number }> {
  const db = createDb(d1);
  const search = options.q?.trim()
    ? or(sql`lower(${user.email}) like ${likePattern(options.q.trim())} escape '\\'`, sql`lower(${user.name}) like ${likePattern(options.q.trim())} escape '\\'`)
    : undefined;
  const page = options.before ? lt(user.createdAt, new Date(options.before)) : undefined;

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
    .orderBy(desc(user.createdAt))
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
  return { users, nextBefore: rows.length > options.limit ? users.at(-1)!.createdAt : null, total: n };
}
