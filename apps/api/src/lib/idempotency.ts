import type { D1Database } from "@cloudflare/workers-types";
import { ErrorCode } from "@trace/shared";
import type { Context, MiddlewareHandler } from "hono";
import { routePath } from "hono/route";
import type { Bindings } from "../env";
import { apiError } from "./errors";
import { WRITE_SAFETY } from "./write-safety";
import { log } from "./telemetry/log";
import { currentContext } from "./telemetry/request-context";

// Replay of an answer by Idempotency-Key (ADR 0032, amendment 2026-12-21), only for routes whose write-safety kind is
// `idempotency-key` (a route that cannot be made safe to repeat by design: today the admin announcement send). Every
// other write route passes straight through, with no claim, no store and no 422 or 503 of ours: they are already safe by
// client ids, X-Base-Updated-At, X-Occurrence or a natural set, and released mobile builds send keys of their own
// (reused per sheet or screen) that must never be refused or replayed. The middleware stays mounted on every write route,
// so a route that switches kind just works.
//
// Cost on a keyed route: a new key is two small D1 writes (claim before, answer after) and no read; a retry is one read.

export const IDEMPOTENCY_HEADER = "idempotency-key";
/** How long an answer is kept: past this a retry runs again. */
export const IDEMPOTENCY_TTL_MS = 24 * 3_600_000;
/** A claim with no answer this old is taken as abandoned (the Worker died mid-request) and may be claimed again. */
export const IDEMPOTENCY_CLAIM_MS = 15_000;
/** A larger answer is not stored (a retry then runs again). */
export const MAX_STORED_BODY = 64 * 1024;
/** Rows removed by one cron run, so a backlog never overruns the CPU budget. */
export const PRUNE_BATCH = 500;

type Env = { Bindings: Bindings; Variables: { user?: { id: string } } };

/** Only a success is kept, as Stripe does: a failed answer (validation, not found, conflict, any 4xx or 5xx) is not saved, so a retry runs again. */
export function isStorable(status: number): boolean {
  return status >= 200 && status < 300;
}

/** The body as canonical JSON (keys sorted, escapes normalised) so a client that re-serialises the same data keeps its hash; text that is not JSON is used as it is. */
export function canonicalBody(text: string): string {
  if (!text) return "";
  try {
    const sort = (v: unknown): unknown =>
      Array.isArray(v)
        ? v.map(sort)
        : v && typeof v === "object"
          ? Object.fromEntries(Object.entries(v as Record<string, unknown>).sort(([x], [y]) => (x < y ? -1 : x > y ? 1 : 0)).map(([k, x]) => [k, sort(x)]))
          : v;
    return JSON.stringify(sort(JSON.parse(text)));
  } catch {
    return text;
  }
}

async function sha256(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

type Stored = { method: string; path: string; request_hash: string; status: number | null; response_body: string | null };

/** Deletes rows older than the TTL, at most PRUNE_BATCH of them; returns how many went. Called by the cron. */
export async function pruneIdempotencyKeys(d1: D1Database, now = Date.now()): Promise<number> {
  const done = await d1
    .prepare(
      `delete from idempotency_keys where rowid in (select rowid from idempotency_keys where created_at < ?1 order by created_at limit ${PRUNE_BATCH})`,
    )
    .bind(now - IDEMPOTENCY_TTL_MS)
    .run();
  return done.meta.changes ?? 0;
}

/** The kind of the route being answered: the last matched route is the handler (the ones before it are middleware). */
export function routeKind(c: Context): string | undefined {
  return WRITE_SAFETY[`${c.req.method} ${routePath(c, -1)}`];
}

/**
 * Route middleware for writes, mounted after requireAuth (or requireAdmin) and the limiter on every write route. It does
 * nothing unless the route's kind is `idempotency-key`. There: 400 for a malformed key; 422 IDEMPOTENCY_KEY_REUSED when
 * the key was used for another request; 503 IDEMPOTENCY_IN_PROGRESS with Retry-After (every client retries a 5xx) while
 * the first try still runs; otherwise the first try's answer, kept only when it was a 2xx.
 */
export const idempotent: MiddlewareHandler<Env> = async (c, next) => {
  const method = c.req.method;
  if (method === "GET" || method === "HEAD" || method === "OPTIONS") return next();
  const key = c.req.header(IDEMPOTENCY_HEADER);
  if (key === undefined || routeKind(c) !== "idempotency-key") return next();
  const userId = c.var.user?.id ?? currentContext()?.userId;
  if (!userId) return next();
  if (!/^[\x21-\x7e]{1,255}$/.test(key)) {
    return apiError(c, 400, ErrorCode.VALIDATION_ERROR, "Idempotency-Key must be 1 to 255 visible characters.");
  }

  const url = new URL(c.req.url);
  const path = url.pathname + url.search;
  const hash = await sha256(
    [method, path, c.req.header("x-base-updated-at") ?? "", c.req.header("x-occurrence") ?? "", canonicalBody(await c.req.text())].join("\n"),
  );
  const DB = c.env.DB;
  const now = Date.now();

  // Claim first: the common case (a new key) costs no read. The primary key makes it atomic across Workers.
  let claimed: boolean;
  try {
    const claim = await DB.prepare(
      "insert into idempotency_keys (user_id, key, method, path, request_hash, created_at) values (?1, ?2, ?3, ?4, ?5, ?6) on conflict do nothing",
    )
      .bind(userId, key, method, path.split("?")[0], hash, now)
      .run();
    claimed = claim.meta.changes > 0;
  } catch (error) {
    // The table failing must not block saving money: carry on without the key (the per-route safety still holds).
    log("warn", "idempotency.failed", { step: "claim", error: error instanceof Error ? error.message : "unknown" });
    return next();
  }

  if (!claimed) {
    const row = await DB.prepare("select method, path, request_hash, status, response_body from idempotency_keys where user_id = ?1 and key = ?2")
      .bind(userId, key)
      .first<Stored>();
    // Pruned between the claim and the read: nothing to compare, so run it as a new key without a stored answer.
    if (!row) return next();
    if (row.method !== method || row.path !== path.split("?")[0] || row.request_hash !== hash) {
      return apiError(c, 422, "IDEMPOTENCY_KEY_REUSED", "This Idempotency-Key was already used for a different request.");
    }
    if (row.status !== null) {
      c.header("idempotent-replayed", "true");
      c.header("content-type", "application/json");
      if (row.status === 204 || row.status === 205) return c.body(null, row.status as 204);
      return c.body(row.response_body ?? "", row.status as 200);
    }
    // Still running, or abandoned: take an abandoned claim over (one winner, by the guarded update).
    const taken = await DB.prepare("update idempotency_keys set created_at = ?3 where user_id = ?1 and key = ?2 and status is null and created_at < ?4")
      .bind(userId, key, now, now - IDEMPOTENCY_CLAIM_MS)
      .run();
    if (taken.meta.changes === 0) {
      c.header("retry-after", "1");
      return apiError(c, 503, "IDEMPOTENCY_IN_PROGRESS", "The first try of this request is still running. Try again in a moment.");
    }
  }

  const release = () =>
    DB.prepare("delete from idempotency_keys where user_id = ?1 and key = ?2 and status is null")
      .bind(userId, key)
      .run()
      .catch(() => undefined);
  // The handler and the store run under waitUntil too: a client that disconnects must not leave a claim stuck.
  const work = (async () => {
    try {
      await next();
    } catch (error) {
      await release();
      throw error;
    }
    try {
      const status = c.res.status;
      if (!isStorable(status)) return void (await release());
      const text = await c.res.clone().text();
      if (text.length > MAX_STORED_BODY) return void (await release());
      await DB.prepare("update idempotency_keys set status = ?3, response_body = ?4 where user_id = ?1 and key = ?2")
        .bind(userId, key, status, text)
        .run();
    } catch (error) {
      log("warn", "idempotency.failed", { step: "store", error: error instanceof Error ? error.message : "unknown" });
      await release();
    }
  })();
  try {
    c.executionCtx.waitUntil(work.catch(() => undefined));
  } catch {
    // No execution context (tests).
  }
  await work;
};
