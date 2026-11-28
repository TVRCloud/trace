import { adminAudit, user } from "@trace/db";
import { desc, eq, lt } from "drizzle-orm";
import type { D1Database } from "@cloudflare/workers-types";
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

/** Newest first, `limit` at a time; `before` (Unix ms) continues from the previous page. */
export async function listAudit(d1: D1Database, options: { limit: number; before?: number }): Promise<{ entries: AuditEntry[]; nextBefore: number | null }> {
  const rows = await createDb(d1)
    .select({ entry: adminAudit, actorName: user.name })
    .from(adminAudit)
    .leftJoin(user, eq(user.id, adminAudit.actorId))
    .where(options.before ? lt(adminAudit.createdAt, options.before) : undefined)
    .orderBy(desc(adminAudit.createdAt))
    .limit(options.limit + 1)
    .all();
  const page = rows.slice(0, options.limit);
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
    nextBefore: rows.length > options.limit ? page.at(-1)!.entry.createdAt : null,
  };
}
