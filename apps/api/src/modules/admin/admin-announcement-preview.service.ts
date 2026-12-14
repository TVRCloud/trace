import type { D1Database } from "@cloudflare/workers-types";
import type { AnnouncementPreview } from "@trace/shared/admin-dashboard";
import { inQuietHours, localDay } from "../notifications/notifications.push-plan";
import { DAILY_CAP } from "@trace/shared/notifications";

// What a send would do, before it is sent (ADR 0038): the same rules the fan-out and the send step use, read-only. Who
// counts (the announcement switch, ids that exist) is the fan-out's WHERE; "has a phone" is the fan-out's `exists` on a live
// fcm endpoint; quiet hours and the daily cap are the send step's (`inQuietHours`, `localDay` and DAILY_CAP from the push plan),
// worked out per time zone, not per person.
//
// Cost, one D1 batch (one subrequest) of two reads. Bound for `all`: the first reads each account once (the user table, its
// settings and one live-device probe each) and returns one row per distinct (zone, quiet hours) group, a handful, so the Worker
// does almost no work; the second reads the rows pushed in the last 36 hours (`notifications_sent_idx`), at most DAILY_CAP plus a
// summary a person a day, and returns one row per person who got one. At a few thousand accounts that is a few thousand rows read.

const SINCE_MS = 36 * 3_600_000;

const LIVE_PHONE = `exists (select 1 from push_endpoints e join session s on s.id = e.session_id where e.user_id = u.id and e.kind = 'fcm' and s.expires_at > ?1)`;

/**
 * People who got a push lately and would be sent this one: their zone, quiet hours, when each push went, and their oldest
 * "N new" summary stamp. `group by +x.user_id` (a unary plus keeps the planner off the per-user index) lets the
 * `notifications_sent_idx` range on `pushed_at` drive the read, so it costs the last 36 hours of pushes, not every person's rows.
 */
export const pushedSql = (only: boolean) => `select coalesce(us.timezone, 'UTC') as tz, coalesce(ns.quiet_start, 1320) as qs, coalesce(ns.quiet_end, 480) as qe,
         group_concat(x.pushed_at) as at,
         (select min(coalesce(e.summary_at, 0)) from push_endpoints e join session s on s.id = e.session_id where e.user_id = u.id and e.kind = 'fcm' and s.expires_at > ?1) as summaryAt
    from notifications x join "user" u on u.id = x.user_id left join user_settings us on us.user_id = u.id left join notification_settings ns on ns.user_id = u.id
   where x.push_state = 'sent' and x.pushed_at >= ?3${only ? " and u.id in (select value from json_each(?2))" : ""}
   group by +x.user_id
  having coalesce(ns.announcement, 1) = 1 and ${LIVE_PHONE}`;

export async function previewAnnouncement(d1: D1Database, input: { audience: "all" | "users"; urgent: boolean; userIds?: string[] | undefined }, now = Date.now()): Promise<AnnouncementPreview> {
  const only = input.audience === "users";
  const ids = JSON.stringify(input.userIds ?? []);
  const [groups, pushed] = await d1.batch([
    d1
      .prepare(
        `select coalesce(us.timezone, 'UTC') as tz, coalesce(ns.quiet_start, 1320) as qs, coalesce(ns.quiet_end, 480) as qe,
                count(*) as recipients, coalesce(sum(${LIVE_PHONE}), 0) as phones
           from "user" u left join user_settings us on us.user_id = u.id left join notification_settings ns on ns.user_id = u.id
          where coalesce(ns.announcement, 1) = 1${only ? " and u.id in (select value from json_each(?2))" : ""}
          group by tz, qs, qe`,
      )
      .bind(...(only ? [now, ids] : [now])),
    d1.prepare(pushedSql(only)).bind(now, ids, now - SINCE_MS),
  ]);
  let recipients = 0;
  let withPhone = 0;
  let quiet = 0;
  for (const g of (groups?.results ?? []) as { tz: string; qs: number; qe: number; recipients: number; phones: number }[]) {
    recipients += g.recipients;
    withPhone += g.phones;
    if (!input.urgent && inQuietHours(localDay(g.tz, now).minutes, g.qs, g.qe)) quiet += g.phones;
  }
  let overCap = 0;
  let overAndQuiet = 0;
  let summaryOnly = 0;
  for (const p of (pushed?.results ?? []) as { tz: string; qs: number; qe: number; at: string; summaryAt: number | null }[]) {
    const day = localDay(p.tz, now);
    if (p.at.split(",").filter((t) => Number(t) >= day.start).length < DAILY_CAP) continue;
    overCap++;
    // In quiet hours (unless urgent) the send step holds the row before it looks at the cap, so no summary goes now either.
    if (!input.urgent && inQuietHours(day.minutes, p.qs, p.qe)) overAndQuiet++;
    else if ((p.summaryAt ?? Number.POSITIVE_INFINITY) < day.start) summaryOnly++;
  }
  return { recipients, withPhone, inboxOnly: recipients - withPhone, inQuietHours: quiet, overCap, instant: withPhone - quiet - overCap + overAndQuiet, summaryOnly };
}
