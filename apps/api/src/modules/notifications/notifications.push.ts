import type { D1Database, D1PreparedStatement } from "@cloudflare/workers-types";
import { NOTIFICATION_KINDS, type PushNote } from "@trace/shared/notifications";
import { pushUserMark } from "@trace/shared/push-user-mark";
import { fcmConfig, forgetAccessToken, getAccessToken } from "../../lib/push/fcm";
import type { FcmEnv } from "../../lib/push/fcm";
import type { PushOutcome } from "../../lib/push/send";
import { log } from "../../lib/telemetry/log";
import { type Sent, deliverTo, endpointStatements } from "./notifications.deliver";
import { type PendingRow, STALE_MS, planPush } from "./notifications.push-plan";

// The send step of the notifications pipeline (ADR 0038, release 2): pushes what the create step made. It has its own cron
// (PUSH_CRON, every minute) with its own subrequest budget, and does not run in the create run, so two runs never overlap on
// the same rows (minute runs finish in seconds). D1 queries and fetches both count as subrequests (50 on Workers Free); this step plans to stay within
// SUBREQUEST_LIMIT for the whole run, create step included.

/** Subrequests the whole run may use (Workers Free allows 50; five are kept back). */
/** The cron expression of the send run (wrangler.jsonc `triggers.crons`): every minute, so a push goes out within about a minute. */
export const PUSH_CRON = "* * * * *";
/** The idle sweeps (rows of people whose device is gone) run on minutes that divide by this, so a quiet minute costs one query. */
export const SWEEP_EVERY_MINUTES = 10;
const sweepDue = (now: number) => new Date(now).getUTCMinutes() % SWEEP_EVERY_MINUTES === 0;

export const SUBREQUEST_LIMIT = 45;
/** Rows read per run. */
export const SEND_ROWS = 20;
/** Sends (fetches) one run may make, however much of the budget is left. */
export const SEND_MAX = 20;
/**
 * Subrequests this step uses besides the sends: the rows (1), the access token (1 read, 1 fetch and 1 write when it
 * needs renewing) and the final batch (1).
 */
export const SEND_OVERHEAD = 5;
const SINCE_MS = 36 * 3_600_000;

/**
 * Limits a run to the rows of one announcement (its dedupe key), inside a request that has already used `usedQueries`
 * subrequests: the plan then keeps the whole invocation within `limit`. No sweeps run in a scoped run.
 */
export type PushScope = { dedupeKey: string; limit: number };

export type PushResult = { configured: boolean; rows: number; sent: number; skipped: number; delayed: number; failed: number; held: number; fetches: number; queries: number; deadEndpoints: number };
const empty = (configured: boolean): PushResult => ({ configured, rows: 0, sent: 0, skipped: 0, delayed: 0, failed: 0, held: 0, fetches: 0, queries: 0, deadEndpoints: 0 });

const FLAGS = NOTIFICATION_KINDS.map((k) => `coalesce(ns.${k}, 1) as ${k}`).join(", ");
const SELECT = `
  select n.id, n.user_id as userId, n.kind, n.title, n.body, n.link, n.data, n.created_at as createdAt,
         coalesce(us.timezone, 'UTC') as tz, coalesce(ns.quiet_start, 1320) as qs, coalesce(ns.quiet_end, 480) as qe, coalesce(json_extract(n.data, '$.urgent'), 0) as urgent, ${FLAGS},
         (n.read_at is not null or n.deleted_at is not null) as gone,
         (select json_group_array(json_object('id', e.id, 'token', e.token, 'summaryAt', e.summary_at))
            from push_endpoints e join session ss on ss.id = e.session_id
           where e.user_id = n.user_id and e.kind = 'fcm' and ss.expires_at > ?1) as endpoints,
         (select group_concat(x.pushed_at) from notifications x
           where x.user_id = n.user_id and x.push_state = 'sent' and x.created_at >= ?4 and x.pushed_at >= ?3) as sentAt
    from notifications n
    left join user_settings us on us.user_id = n.user_id
    left join notification_settings ns on ns.user_id = n.user_id
   where n.push_state = 'pending' and n.deliver_after <= ?1
     and (?5 is null or n.dedupe_key = ?5)
     and exists (select 1 from push_endpoints e join session ss on ss.id = e.session_id where e.user_id = n.user_id and e.kind = 'fcm' and ss.expires_at > ?1)
   order by (n.kind = 'announcement'), n.deliver_after, n.id
   limit ?2`;

/** Rows read in the sweep below. */
export const CLEANUP_ROWS = 100;
/**
 * Pending rows due now whose person has no live device (never had one made after, signed out, session expired, device removed
 * since): skipped, so they never clog the read above. Bounded, and walks the queue index in order.
 */
const CLEANUP = `update notifications set push_state = 'skipped', push_note = 'no_device' where id in (
  select n.id from notifications n
   where n.push_state = 'pending' and n.deliver_after <= ?1
     and not exists (select 1 from push_endpoints e join session ss on ss.id = e.session_id where e.user_id = n.user_id and e.kind = 'fcm' and ss.expires_at > ?1)
   order by n.deliver_after, n.id limit ?2)`;

/** Rows come back with the switches as top-level columns; the plan wants them under `enabled`. */
function toRow(raw: Record<string, unknown>): PendingRow {
  const enabled = Object.fromEntries(NOTIFICATION_KINDS.map((k) => [k, Number(raw[k])])) as PendingRow["enabled"];
  return { ...(raw as unknown as PendingRow), enabled };
}

/** Settles a pending row. `note` says why it was skipped; every other state clears it (a sent row carries none). */
const mark = (d1: D1Database, id: string, state: string, now: number | null, note: PushNote | null = null): D1PreparedStatement =>
  d1.prepare("update notifications set push_state = ?2, pushed_at = ?3, push_note = ?4 where id = ?1 and push_state = 'pending'").bind(id, state, now, note);

/** A row that stays pending because Google or the network said try again (429, 5xx, network, our 401): the admin queue shows it as retrying. */
const holdForRetry = (d1: D1Database, id: string): D1PreparedStatement =>
  d1.prepare("update notifications set push_note = 'retry' where id = ?1 and push_state = 'pending'").bind(id);

/** Without FCM credentials nothing is sent and nothing waits forever: a row older than the stale limit is skipped. */
async function expireOnly(d1: D1Database, now: number, result: PushResult): Promise<PushResult> {
  const done = await d1.prepare("update notifications set push_state = 'skipped', push_note = 'stale' where push_state = 'pending' and deliver_after <= ?1 and created_at < ?2").bind(now, now - STALE_MS).run();
  result.queries = 1;
  result.skipped = done.meta.changes ?? 0;
  return result;
}

/**
 * Pushes the rows that are due. `usedQueries` is what the create step already sent, so the whole run stays within
 * SUBREQUEST_LIMIT. Reads: the due rows with their devices (1 query), the access token (0 to 2 queries, 0 or 1 fetch).
 * Then one fetch per device and one batch that marks the rows and tidies the devices. Quiet hours move a row's
 * `deliver_after`; the daily cap sends one summary, after which the rows it covers are skipped; a person with no device has their rows skipped.
 */
export async function sendNotifications(
  d1: D1Database,
  env: FcmEnv,
  usedQueries = 0,
  now = Date.now(),
  fetcher: typeof fetch = fetch,
  scope?: PushScope,
): Promise<PushResult> {
  const config = fcmConfig(env);
  const result = empty(config !== null);
  if (!config) return !scope && sweepDue(now) ? expireOnly(d1, now, result) : result;
  const budget = Math.min(SEND_MAX, (scope?.limit ?? SUBREQUEST_LIMIT) - usedQueries - SEND_OVERHEAD);
  if (budget < 1) return result;

  const { results } = await d1.prepare(SELECT).bind(now, SEND_ROWS, now - SINCE_MS, now - STALE_MS - SINCE_MS, scope?.dedupeKey ?? null).all<Record<string, unknown>>();
  result.queries = 1;
  result.rows = results.length;
  if (results.length === 0) {
    if (scope || !sweepDue(now)) return result;
    const swept = await d1.prepare(CLEANUP).bind(now, CLEANUP_ROWS).run();
    result.queries++;
    result.skipped += swept.meta.changes ?? 0;
    return result;
  }
  const plan = planPush(results.map(toRow), now, budget);

  const sends: Sent[] = [];
  const outcomes = new Map<string, PushOutcome[]>();
  const summarised: string[] = [];
  let authFailed = false;
  if (plan.deliveries.length > 0) {
    try {
      const access = await getAccessToken(d1, config, now, fetcher);
      result.queries += access.queries;
      result.fetches += access.fetches;
      const auth = { projectId: config.projectId, accessToken: access.token };
      // One delivery after another (its devices at once): on a 429 the rest of the run stops, and those rows stay pending.
      for (const d of plan.deliveries) {
        const got = await deliverTo(auth, d.endpoints, { ...d.message, u: await pushUserMark(d.userId) }, fetcher);
        result.fetches += got.length;
        d.endpoints.forEach((target, j) => sends.push({ target, outcome: got[j] ?? "retry", summary: d.rowId === null }));
        if (d.rowId) outcomes.set(d.rowId, got);
        else if (got.includes("ok")) summarised.push(...d.covers);
        if (got.includes("limited")) {
          log("warn", "notify.push_limited", {});
          break;
        }
      }
    } catch (error) {
      authFailed = true;
      log("error", "notify.push_auth_failed", { error: error instanceof Error ? error.message : String(error) });
    }
  }

  // The sweep is for the cron's whole queue; a scoped run (one announcement, inside a request) leaves it out.
  const writes: D1PreparedStatement[] = scope ? [] : [d1.prepare(CLEANUP).bind(now, CLEANUP_ROWS)];
  for (const id of plan.skip) writes.push(mark(d1, id, "skipped", null, plan.notes[id] ?? null));
  for (const d of plan.delay) writes.push(d1.prepare("update notifications set deliver_after = ?2, push_note = ?3 where id = ?1 and push_state = 'pending'").bind(d.id, d.deliverAfter, d.note));
  // Folded into a summary that reached a device: skipped as 'summarised', so the admin can say "got a summary push".
  for (const id of summarised) writes.push(mark(d1, id, "skipped", null, "summarised"));
  // Google was never reached (our access token could not be made): every row that was about to go is kept and shown as retrying.
  if (authFailed) for (const d of plan.deliveries) if (d.rowId) writes.push(holdForRetry(d1, d.rowId));
  for (const [id, got] of outcomes) {
    const waiting = got.some((o) => o === "retry" || o === "limited" || o === "unauthorized");
    const allDead = got.length > 0 && got.every((o) => o === "dead");
    if (got.includes("ok")) writes.push(mark(d1, id, "sent", now));
    else if (!waiting) writes.push(mark(d1, id, allDead ? "skipped" : "failed", null, allDead ? "no_device" : null));
    else writes.push(holdForRetry(d1, id));
    result.sent += got.includes("ok") ? 1 : 0;
    result.failed += !got.includes("ok") && !waiting && !allDead && got.length > 0 ? 1 : 0;
  }
  // A 401 also drops the cached access token from D1 (in this batch) and from memory, so the next run gets a fresh one.
  const tidy = endpointStatements(d1, sends, now);
  if (tidy.unauthorized) forgetAccessToken();
  result.deadEndpoints = tidy.dead;
  writes.push(...tidy.statements);
  result.skipped += plan.skip.length + summarised.length;
  result.delayed = plan.delay.length;
  result.held = Math.max(0, result.rows - plan.skip.length - plan.delay.length - outcomes.size);
  if (writes.length === 0) return result;
  const done = await d1.batch(writes);
  result.queries++;
  if (!scope) result.skipped += done[0]?.meta.changes ?? 0;
  return result;
}
