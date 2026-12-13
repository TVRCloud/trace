import type { D1Database } from "@cloudflare/workers-types";
import { hashPassword, needsRehash } from "./password";

/**
 * After a successful email sign-in: when the stored hash uses fewer iterations than now, store a new one (ADR 0009
 * amendment). One indexed read per sign-in; the rehash itself only runs for an old hash. The update matches only the
 * hash that was read, so a password change landing in between is never overwritten. True when it rehashed.
 */
export async function upgradePasswordHash(d1: D1Database, userId: string, password: string): Promise<boolean> {
  const row = await d1
    .prepare("select id, password from account where user_id = ?1 and provider_id = 'credential'")
    .bind(userId)
    .first<{ id: string; password: string | null }>();
  if (!row?.password || !needsRehash(row.password)) return false;
  const next = await hashPassword(password);
  const result = await d1
    .prepare("update account set password = ?1, updated_at = ?2 where id = ?3 and password = ?4")
    .bind(next, Date.now(), row.id, row.password)
    .run();
  return result.meta.changes > 0;
}
