import { adminAudit, user } from "@trace/db";
import { and, desc, eq, isNull, lt, or } from "drizzle-orm";
import type { D1Database } from "@cloudflare/workers-types";
import { newId } from "@trace/shared/id";
import { createDb } from "../../lib/db";

export type AuditEntry = {
  id: string;
  action: string;
  target: string | null;
  before: unknown;
  after: unknown;
  actor: { id: string; name: string } | null;
  requestId: string | null;
  createdAt: number;
};

function parse(value: string | null): unknown {
  if (value === null) return null;
  try {
    return JSON.parse(value);
  } catch {
    return value;
  }
}

export type AuditQuery = {
  limit: number;
  /** Continue after this entry: its createdAt and id (the pair is the sort key, so equal times never skip or repeat a row). */
  before?: number | undefined;
  beforeId?: string | undefined;
  /** Only this action ("config.change"). */
  action?: string | undefined;
  /** Only this person's id, or "none" for entries with no actor (the system). */
  actor?: string | undefined;
};

/** Newest first, `limit` at a time, optionally filtered by action and actor; (`before`, `beforeId`) continues from the previous page. */
export async function listAudit(d1: D1Database, options: AuditQuery): Promise<{ entries: AuditEntry[]; nextBefore: number | null; nextBeforeId: string | null }> {
  const after =
    options.before === undefined
      ? undefined
      : options.beforeId === undefined
        ? lt(adminAudit.createdAt, options.before)
        : or(lt(adminAudit.createdAt, options.before), and(eq(adminAudit.createdAt, options.before), lt(adminAudit.id, options.beforeId)));
  const actor = options.actor === undefined ? undefined : options.actor === "none" ? isNull(adminAudit.actorId) : eq(adminAudit.actorId, options.actor);
  const rows = await createDb(d1)
    .select({ entry: adminAudit, actorName: user.name })
    .from(adminAudit)
    .leftJoin(user, eq(user.id, adminAudit.actorId))
    .where(and(after, options.action ? eq(adminAudit.action, options.action) : undefined, actor))
    .orderBy(desc(adminAudit.createdAt), desc(adminAudit.id))
    .limit(options.limit + 1)
    .all();
  const page = rows.slice(0, options.limit);
  const last = page.at(-1)?.entry;
  const more = rows.length > options.limit && last;
  return {
    entries: page.map(({ entry, actorName }) => ({
      id: entry.id,
      action: entry.action,
      target: entry.target,
      before: parse(entry.before),
      after: parse(entry.after),
      actor: entry.actorId ? { id: entry.actorId, name: actorName ?? "Deleted user" } : null,
      requestId: entry.requestId,
      createdAt: entry.createdAt,
    })),
    nextBefore: more ? last.createdAt : null,
    nextBeforeId: more ? last.id : null,
  };
}

/** How long one "viewed the user list" row covers: later views by the same admin inside it are not logged again. */
export const USERS_VIEW_WINDOW_MS = 10 * 60_000;

/**
 * Records that an admin viewed the user list, at most once per admin per 10 minutes (searching and paging would
 * otherwise bury the log). One statement: the insert carries its own "no row in the window yet" check, which reads the
 * (actor, created_at) index. Returns whether a row was written.
 */
export async function recordUsersView(d1: D1Database, view: { actorId: string; after: unknown; requestId: string | null }, now = Date.now()): Promise<boolean> {
  const res = await d1
    .prepare(
      `insert into admin_audit (id, actor_id, action, after, request_id, created_at)
       select ?1, ?2, 'users.view', ?3, ?4, ?5
        where not exists (select 1 from admin_audit where actor_id = ?2 and action = 'users.view' and created_at > ?6)`,
    )
    .bind(newId(), view.actorId, JSON.stringify(view.after), view.requestId, now, now - USERS_VIEW_WINDOW_MS)
    .run();
  return (res.meta.changes ?? 0) > 0;
}
