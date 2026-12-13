import type { D1Database } from "@cloudflare/workers-types";
import { pushEndpoints } from "@trace/db";
import { newId } from "@trace/shared/id";
import { and, eq, sql } from "drizzle-orm";
import { createDb } from "../../lib/db";

// Push endpoints (ADR 0038, release 2): the devices a person's alerts may be pushed to, one per session. A token is a
// credential for reaching the device: nothing here returns it, and nothing logs it.

/** Devices one person may have; the one seen longest ago is dropped past this. */
export const ENDPOINTS_MAX = 10;

export type RegisterInput = { kind: "fcm"; token: string; label?: string | undefined };

/**
 * Registers this session's device, or refreshes it. A token already known (the same phone after a sign-out and
 * sign-in as someone else) moves to this person and session. A new token from the same session replaces the old one
 * (Android rotates tokens). Past ENDPOINTS_MAX the least recently seen goes. One batch.
 */
export async function registerEndpoint(d1: D1Database, userId: string, sessionId: string, input: RegisterInput, now = Date.now()): Promise<void> {
  const db = createDb(d1);
  const label = input.label || null;
  await db.batch([
    db
      .insert(pushEndpoints)
      .values({ id: newId(), userId, sessionId, kind: input.kind, token: input.token, label, createdAt: now, lastSeenAt: now })
      .onConflictDoUpdate({
        target: [pushEndpoints.kind, pushEndpoints.token],
        set: { userId, sessionId, label, lastSeenAt: now, failCount: 0 },
      }),
    db.delete(pushEndpoints).where(and(eq(pushEndpoints.sessionId, sessionId), eq(pushEndpoints.kind, input.kind), sql`${pushEndpoints.token} <> ${input.token}`)),
    db.delete(pushEndpoints).where(
      and(
        eq(pushEndpoints.userId, userId),
        sql`${pushEndpoints.id} not in (select id from push_endpoints where user_id = ${userId} order by last_seen_at desc, id desc limit ${ENDPOINTS_MAX})`,
      ),
    ),
  ]);
}

/** Removes this session's devices (sign-out, or push turned off). Removing none is fine. */
export async function removeSessionEndpoints(d1: D1Database, userId: string, sessionId: string): Promise<void> {
  await createDb(d1).delete(pushEndpoints).where(and(eq(pushEndpoints.userId, userId), eq(pushEndpoints.sessionId, sessionId)));
}

export type OwnEndpoint = { id: string; token: string };

/** A person's devices, for the test push (never returned to a client). */
export async function listOwnEndpoints(d1: D1Database, userId: string): Promise<OwnEndpoint[]> {
  return createDb(d1)
    .select({ id: pushEndpoints.id, token: pushEndpoints.token })
    .from(pushEndpoints)
    .where(and(eq(pushEndpoints.userId, userId), eq(pushEndpoints.kind, "fcm")))
    .limit(ENDPOINTS_MAX);
}
