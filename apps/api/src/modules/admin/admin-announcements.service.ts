import type { D1Database } from "@cloudflare/workers-types";
import { decodeNotificationCursor, encodeNotificationCursor } from "@trace/shared/notifications";
import type { AnnouncementDetail, AnnouncementPhone, AnnouncementStatus } from "@trace/shared/admin-dashboard";
import { newId } from "@trace/shared/id";
import type { PushNote } from "@trace/shared/notifications";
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
    .prepare("insert into announcements (id, title, body, link, audience, recipients, created_by, created_at, urgent) values (?, ?, ?, ?, ?, changes(), ?, ?, ?)")
    .bind(id, input.title, input.body, input.link, input.audience, createdBy, now, input.urgent ? 1 : 0);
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
  urgent: boolean;
  recipients: number;
  readCount: number;
  /** Where the push stands, from the counts of its rows (`announcementStatus`). */
  status: AnnouncementStatus;
  createdAt: number;
  createdBy: { id: string; name: string; email: string } | null;
};

type Row = Omit<AnnouncementItem, "createdBy" | "readCount" | "status" | "urgent"> & { urgent: number; byId: string | null; byName: string | null; byEmail: string | null };

/** The push counts of an announcement's rows: sent to a phone, still waiting, left to the inbox (skipped or failed) and read. */
export type Funnel = { recipients: number; sent: number; waiting: number; inbox: number; read: number };

/**
 * `delivered`: nothing waits and at least one phone got it. `waiting`: nothing sent yet and some wait. `partly`: some sent and
 * some wait. `inbox_only`: nothing waits and no phone got it (also an announcement nobody received).
 */
export function announcementStatus(f: Pick<Funnel, "sent" | "waiting">): AnnouncementStatus {
  if (f.waiting === 0) return f.sent > 0 ? "delivered" : "inbox_only";
  return f.sent > 0 ? "partly" : "waiting";
}

const FUNNEL = `count(*) as recipients, coalesce(sum(push_state = 'sent'), 0) as sent, coalesce(sum(push_state = 'pending'), 0) as waiting,
  coalesce(sum(push_state in ('skipped', 'failed')), 0) as inbox, coalesce(sum(read_at is not null), 0) as read`;

/**
 * One page, newest first (keyset on created_at, id). The counts of the page's announcements (read, and where the push
 * stands) come from one grouped read of their inbox rows through the partial index on the dedupe key (kind = 'announcement'),
 * so a page of 20 reads only the rows of those 20.
 */
export async function listAnnouncements(d1: D1Database, cursor?: string): Promise<{ items: AnnouncementItem[]; nextCursor: string | null } | null> {
  const after = cursor ? decodeNotificationCursor(cursor) : null;
  if (cursor && !after) return null;
  const { results } = await d1
    .prepare(
      `select a.id, a.title, a.body, a.link, a.audience, a.urgent, a.recipients, a.created_at as createdAt,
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
  const counts = new Map<string, Funnel>();
  if (page.length > 0) {
    const { results: funnels } = await d1
      .prepare(`select dedupe_key as k, ${FUNNEL} from notifications where kind = 'announcement' and dedupe_key in (select value from json_each(?1)) group by dedupe_key`)
      .bind(JSON.stringify(page.map((a) => `announcement:${a.id}`)))
      .all<Funnel & { k: string }>();
    for (const f of funnels) counts.set(f.k, f);
  }
  return {
    items: page.map(({ byId, byName, byEmail, urgent, ...a }) => {
      const f = counts.get(`announcement:${a.id}`) ?? { recipients: 0, sent: 0, waiting: 0, inbox: 0, read: 0 };
      return { ...a, urgent: urgent === 1, readCount: f.read, status: announcementStatus(f), createdBy: byId ? { id: byId, name: byName ?? "", email: byEmail ?? "" } : null };
    }),
    nextCursor: results.length > ANNOUNCEMENTS_PAGE && last ? encodeNotificationCursor(last) : null,
  };
}

export const ANNOUNCEMENT_PEOPLE_PAGE = 50;

/** A cursor for the people list is the inbox row's rowid, a plain number. */
export const PEOPLE_CURSOR = /^[0-9]{1,15}$/;

/**
 * One announcement with its funnel and a page of its recipients (null when there is no such announcement). The people
 * are the announcement's own inbox rows read through the partial index on the dedupe key, which carries the rowid, so
 * `rowid > cursor` pages in index order with no sort and no OFFSET: a page reads 51 rows, the funnel reads each row once (at most
 * one per account). Nothing is written.
 */
export async function getAnnouncement(d1: D1Database, id: string, cursor?: string, now = Date.now()): Promise<AnnouncementDetail | null> {
  const key = `announcement:${id}`;
  const [head, funnel, people] = await d1.batch([
    d1.prepare(`select a.id, a.title, a.body, a.link, a.audience, a.urgent, a.recipients, a.created_at as createdAt, u.id as byId, u.name as byName, u.email as byEmail
                  from announcements a left join "user" u on u.id = a.created_by where a.id = ?1`).bind(id),
    d1.prepare(`select ${FUNNEL} from notifications where kind = 'announcement' and dedupe_key = ?1`).bind(key),
    d1
      .prepare(
        `select n.rowid as rid, n.user_id as userId, u.name as name, u.email as email, n.push_state as state, n.push_note as note,
                n.pushed_at as pushedAt, n.read_at as readAt, n.deliver_after as deliverAfter
           from notifications n join "user" u on u.id = n.user_id
          where n.kind = 'announcement' and n.dedupe_key = ?1 and n.rowid > ?2
          order by n.rowid limit ?3`,
      )
      .bind(key, cursor ? Number(cursor) : 0, ANNOUNCEMENT_PEOPLE_PAGE + 1),
  ]);
  const a = head?.results[0] as (Omit<Row, "recipients"> & { recipients: number }) | undefined;
  if (!a) return null;
  const f = (funnel?.results[0] ?? { recipients: 0, sent: 0, waiting: 0, inbox: 0, read: 0 }) as Funnel;
  const rows = (people?.results ?? []) as { rid: number; userId: string; name: string; email: string; state: string; note: PushNote | null; pushedAt: number | null; readAt: number | null; deliverAfter: number | null }[];
  const page = rows.slice(0, ANNOUNCEMENT_PEOPLE_PAGE);
  const phone = (state: string): AnnouncementPhone => (state === "sent" ? "sent" : state === "pending" ? "waiting" : "inbox_only");
  return {
    announcement: {
      id: a.id,
      title: a.title,
      body: a.body,
      link: a.link,
      audience: a.audience,
      urgent: a.urgent === 1,
      recipients: a.recipients,
      createdAt: a.createdAt,
      createdBy: a.byId ? { id: a.byId, name: a.byName ?? "", email: a.byEmail ?? "" } : null,
    },
    funnel: { recipients: f.recipients, sentToPhone: f.sent, waiting: f.waiting, inboxOnly: f.inbox, read: f.read },
    people: page.map((r) => {
      // The queue's rule: a quiet-hours or daily-cap hold counts only while its time is ahead; after that the row is simply due.
      const held = r.state === "pending" && (r.note === "quiet_hours" || r.note === "daily_cap") && (r.deliverAfter ?? 0) > now;
      const expired = r.state === "pending" && (r.note === "quiet_hours" || r.note === "daily_cap") && !held;
      return { userId: r.userId, name: r.name, email: r.email, phone: phone(r.state), note: expired ? null : r.note, pushedAt: r.pushedAt, readAt: r.readAt, deliverAt: held ? r.deliverAfter : null };
    }),
    nextCursor: rows.length > ANNOUNCEMENT_PEOPLE_PAGE && page.length > 0 ? String(page[page.length - 1]?.rid) : null,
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
