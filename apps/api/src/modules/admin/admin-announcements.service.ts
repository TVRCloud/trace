import type { D1Database } from "@cloudflare/workers-types";
import { decodeNotificationCursor, encodeNotificationCursor } from "@trace/shared/notifications";
import { newId } from "@trace/shared/id";
import type { FcmEnv } from "../../lib/push/fcm";
import { log } from "../../lib/telemetry/log";
import { sendNotifications } from "../notifications/notifications.push";

// Admin announcements (ADR 0038, release 2). Sending is three statements in one D1 batch: an INSERT ... SELECT that makes
// one inbox row per recipient (SQL does the fan-out, no loop over people in the Worker), the record of what was
// sent, and its activity log row. A recipient with no live device gets the row `skipped`: the inbox still has it. The cron's send step pushes the rows like any other (quiet hours and the daily cap apply).

export const ANNOUNCEMENTS_PAGE = 20;

// A UUIDv7-shaped id made per row in SQL (the inbox routes take uuids): 48 bits of ms time, version 7, variant 10, random.
// randomblob is evaluated for every row of the SELECT, so each row gets its own.
const ROW_ID = `(substr(printf('%012x', ?1), 1, 8) || '-' || substr(printf('%012x', ?1), 9, 4) || '-7' || substr(r.h, 1, 3) || '-' || substr('89ab', 1 + (random() & 3), 1) || substr(r.h, 4, 3) || '-' || substr(r.h, 7, 12))`;

const FAN_OUT = (only: boolean) => `
  insert or ignore into notifications (id, user_id, kind, dedupe_key, title, body, link, data, created_at, deliver_after, push_state)
  select ${ROW_ID.replace(/r\.h/g, "lower(hex(randomblob(9)))")}, u.id, 'announcement', ?2, ?3, ?4, ?5, ?6, ?1, ?1,
         case when exists (select 1 from push_endpoints e join session s on s.id = e.session_id where e.user_id = u.id and e.kind = 'fcm' and s.expires_at > ?1) then 'pending' else 'skipped' end
    from "user" u left join notification_settings ns on ns.user_id = u.id
   where coalesce(ns.announcement, 1) = 1${only ? " and u.id in (select value from json_each(?7))" : ""}`;

export type NewAnnouncement = { title: string; body: string; link: string | null; audience: "all" | "users"; urgent?: boolean | undefined; userIds?: string[] | undefined };

/**
 * Sends an announcement: a row in the inbox of every person who has not switched announcements off (all people, or the
 * listed ids that exist), and the announcement's own record. `recipients` is how many rows the first statement
 * inserted (`changes()` in the second reads it inside the same batch, so the record and the rows agree).
 */
export async function sendAnnouncement(d1: D1Database, input: NewAnnouncement, createdBy: string | null, requestId: string | null, now = Date.now()): Promise<{ id: string; recipients: number }> {
  const id = newId();
  const fan = d1
    .prepare(FAN_OUT(input.audience === "users"))
    .bind(now, `announcement:${id}`, input.title, input.body, input.link ?? "/notifications", JSON.stringify(input.urgent ? { announcementId: id, urgent: true } : { announcementId: id }), ...(input.audience === "users" ? [JSON.stringify(input.userIds ?? [])] : []));
  const record = d1
    .prepare("insert into announcements (id, title, body, link, audience, recipients, created_by, created_at) values (?, ?, ?, ?, ?, changes(), ?, ?)")
    .bind(id, input.title, input.body, input.link, input.audience, createdBy, now);
  // The activity log row is in the same batch: a send is never unlogged, and a failed batch logs nothing. Title, audience and
  // count only, never the body.
  const audit = d1
    .prepare(
      `insert into admin_audit (id, actor_id, action, target, after, request_id, created_at)
       values (?, ?, 'announcement.send', ?, json_object('title', ?, 'audience', ?, 'recipients', (select recipients from announcements where id = ?), 'urgent', json(?)), ?, ?)`,
    )
    .bind(newId(), createdBy, id, input.title, input.audience, id, input.urgent ? "true" : "false", requestId, now);
  const [fanned] = await d1.batch([fan, record, audit]);
  return { id, recipients: fanned?.meta.changes ?? 0 };
}

export type AnnouncementItem = {
  id: string;
  title: string;
  body: string;
  link: string | null;
  audience: "all" | "users";
  recipients: number;
  readCount: number;
  createdAt: number;
  createdBy: { id: string; name: string; email: string } | null;
};

type Row = Omit<AnnouncementItem, "createdBy"> & { byId: string | null; byName: string | null; byEmail: string | null };

/**
 * One page, newest first (keyset on created_at, id). `readCount` counts the inbox rows of that announcement that were
 * read, through a partial index on the dedupe key (kind = 'announcement'), so a page of 20 reads only those rows.
 */
export async function listAnnouncements(d1: D1Database, cursor?: string): Promise<{ items: AnnouncementItem[]; nextCursor: string | null } | null> {
  const after = cursor ? decodeNotificationCursor(cursor) : null;
  if (cursor && !after) return null;
  const { results } = await d1
    .prepare(
      `select a.id, a.title, a.body, a.link, a.audience, a.recipients, a.created_at as createdAt,
              (select count(*) from notifications n where n.kind = 'announcement' and n.dedupe_key = 'announcement:' || a.id and n.read_at is not null) as readCount,
              u.id as byId, u.name as byName, u.email as byEmail
         from announcements a left join "user" u on u.id = a.created_by
        where (?1 is null or a.created_at < ?1 or (a.created_at = ?1 and a.id < ?2))
        order by a.created_at desc, a.id desc
        limit ?3`,
    )
    .bind(after?.createdAt ?? null, after?.id ?? "", ANNOUNCEMENTS_PAGE + 1)
    .all<Row>();
  const page = results.slice(0, ANNOUNCEMENTS_PAGE);
  const last = page.at(-1);
  return {
    items: page.map(({ byId, byName, byEmail, ...a }) => ({ ...a, createdBy: byId ? { id: byId, name: byName ?? "", email: byEmail ?? "" } : null })),
    nextCursor: results.length > ANNOUNCEMENTS_PAGE && last ? encodeNotificationCursor(last) : null,
  };
}

/** How many people a send-to-everyone would reach now: everyone who has not switched announcements off. */
export async function announcementAudience(d1: D1Database): Promise<number> {
  const row = await d1
    .prepare(`select count(*) as n from "user" u left join notification_settings ns on ns.user_id = u.id where coalesce(ns.announcement, 1) = 1`)
    .first<{ n: number }>();
  return row?.n ?? 0;
}

/**
 * D1 queries the send request itself may have used by the time it pushes: the admin guard's session read (Better Auth does
 * a few), the hourly limit, the send batch, and a margin. Counted pessimistically.
 */
export const REQUEST_QUERIES = 8;
/** Subrequests the whole send request may use (Workers Free allows 50). With REQUEST_QUERIES that leaves 20 device sends. */
export const REQUEST_SUBREQUEST_LIMIT = 40;

/**
 * Pushes the announcement just sent, in the same request but after its answer (`waitUntil`), so it arrives in seconds
 * instead of waiting for the minute run. The same send step as the cron, scoped to this announcement's rows: quiet hours
 * (unless urgent), the daily cap and live devices all apply, at most 20 device sends, and what it does not handle stays
 * pending for the minute run (rows it marks are never sent twice). A failure is logged with counts only and never reaches
 * the caller.
 */
export async function pushAnnouncementNow(d1: D1Database, env: FcmEnv, id: string): Promise<void> {
  try {
    const { configured, ...counts } = await sendNotifications(d1, env, REQUEST_QUERIES, Date.now(), fetch, { dedupeKey: `announcement:${id}`, limit: REQUEST_SUBREQUEST_LIMIT });
    if (configured && counts.rows > 0) log("info", "notify.sent", { ...counts, scope: "announcement" });
  } catch (error) {
    log("error", "notify.announcement_push_failed", { error: error instanceof Error ? error.message : String(error) });
  }
}
