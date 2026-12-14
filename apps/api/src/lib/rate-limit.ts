import type { D1Database } from "@cloudflare/workers-types";
import { rateLimit } from "@trace/db";
import { ErrorCode } from "@trace/shared";
import type { MiddlewareHandler } from "hono";
import { sql } from "drizzle-orm";
import { createDb } from "./db";
import { apiError } from "./errors";
import type { Bindings } from "../env";
import type { AuthVariables } from "./session";
import { log } from "./telemetry/log";

// Per-person limits on signed-in writes. The counters live in D1's rate_limit
// table, next to Better Auth's sign-in limits (the auth object, and memory,
// are per isolate, so an in-memory count would reset). Keys start with "api:"
// so they never meet Better Auth's ("<ip>|<path>"). Fixed one-minute windows,
// one upsert per write. Limits are generous: they stop a runaway client or a
// script, never a person typing.

export const WRITE_LIMITS = {
  /** Every signed-in write (add, edit, delete, reorder, review). */
  write: { max: 120, windowMs: 60_000 },
  /** The phone's capture upload: up to SYNC_BATCH_MAX messages a request. */
  sync: { max: 30, windowMs: 60_000 },
  /** Registering this device for push (PUT /notifications/endpoints): the app does it at most daily. */
  pushRegister: { max: 10, windowMs: 3_600_000 },
  /** The "send me a test push" button. */
  pushTest: { max: 3, windowMs: 3_600_000 },
  /** An admin's "who would this reach" preview of an announcement (a read, but it scans the accounts): 300 an hour, so typing in the composer never hits it. */
  adminPreview: { max: 300, windowMs: 3_600_000 },
} as const;
export type WriteBucket = keyof typeof WRITE_LIMITS;

/** Seconds until a window that started at `windowStart` ends, at least 1: the Retry-After value. */
export function retryAfterSeconds(windowStart: number, windowMs: number, now: number): number {
  return Math.max(1, Math.ceil((windowStart + windowMs - now) / 1000));
}

type Hit = { count: number; lastRequest: number };

/**
 * Adds one to the counter `key` in a fixed window of `windowMs` and returns the
 * count so far and when the window started. One upsert. `last_request` holds when
 * the window started; a window older than windowMs starts again at 1. Shared by
 * the write limits here and the mail caps (lib/mail/deliver.ts).
 */
export async function countHit(DB: D1Database, key: string, windowMs: number, now = Date.now()): Promise<Hit | undefined> {
  const fresh = sql`${rateLimit.lastRequest} <= ${now - windowMs}`;
  return createDb(DB)
    .insert(rateLimit)
    .values({ id: key, key, count: 1, lastRequest: now })
    .onConflictDoUpdate({
      target: rateLimit.key,
      set: {
        count: sql`case when ${fresh} then 1 else ${rateLimit.count} + 1 end`,
        lastRequest: sql`case when ${fresh} then ${now} else ${rateLimit.lastRequest} end`,
      },
    })
    .returning({ count: rateLimit.count, lastRequest: rateLimit.lastRequest })
    .get();
}

const DAY_MS = 86_400_000;

/**
 * Takes one slot of a counter that runs for one UTC day (`<name>:<YYYY-MM-DD>`), unless `max` slots are already
 * taken: then nothing is counted and the answer is null. Several callers can share one counter with different
 * maxima (the mail day cap keeps a reserve for resets this way). One upsert. The row's `last_request` is the end of
 * its day, not a start: Better Auth deletes rate_limit rows whose `last_request` is older than its longest rule
 * window (1 hour), and a day counter must survive that until its day is over. The next day is a new key.
 */
export async function takeDailySlot(DB: D1Database, name: string, max: number, now = Date.now()): Promise<number | null> {
  const day = new Date(now).toISOString().slice(0, 10);
  const key = `${name}:${day}`;
  const row = await createDb(DB)
    .insert(rateLimit)
    .values({ id: key, key, count: 1, lastRequest: Date.parse(`${day}T00:00:00Z`) + DAY_MS })
    .onConflictDoUpdate({ target: rateLimit.key, set: { count: sql`${rateLimit.count} + 1` }, setWhere: sql`${rateLimit.count} < ${max}` })
    .returning({ count: rateLimit.count })
    .get();
  return row?.count ?? null;
}

/** Every rate_limit key that names this person (write limits, mail caps and gaps), for removing them with the account. */
export function userRateLimitKeys(userId: string): string[] {
  return [
    ...(Object.keys(WRITE_LIMITS) as WriteBucket[]).map((bucket) => `api:${bucket}:${userId}`),
    ...(["reset", "verify"] as const).flatMap((kind) => [`mail:${kind}:${userId}`, `mail:${kind}:cooldown:${userId}`]),
  ];
}

/**
 * Counts this write against the person's bucket and refuses it with 429 and
 * Retry-After once the window is full (ADR 0016). Reads pass untouched. Runs
 * after requireAuth and rejectCrossOrigin. If the counter itself fails the
 * write goes through: a limiter fault must not block saving money.
 */
export function limitWrites(bucket: WriteBucket): MiddlewareHandler<{ Bindings: Bindings; Variables: AuthVariables }> {
  const { max, windowMs } = WRITE_LIMITS[bucket];
  return async (c, next) => {
    if (c.req.method === "GET" || c.req.method === "HEAD") return next();
    const userId = c.var.user?.id;
    if (!userId) return next();
    const key = `api:${bucket}:${userId}`;
    const now = Date.now();
    let row: Hit | undefined;
    try {
      row = await countHit(c.env.DB, key, windowMs, now);
    } catch (error) {
      log("warn", "rate_limit.failed", { bucket, error: error instanceof Error ? error.message : "unknown" });
    }
    if (row && row.count > max) {
      log("warn", "rate_limit.hit", { bucket });
      c.header("retry-after", String(retryAfterSeconds(row.lastRequest, windowMs, now)));
      return apiError(c, 429, ErrorCode.RATE_LIMITED, "Too many changes at once. Wait a moment and try again.");
    }
    await next();
  };
}
