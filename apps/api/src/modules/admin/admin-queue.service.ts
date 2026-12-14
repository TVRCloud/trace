import type { D1Database } from "@cloudflare/workers-types";
import type { NotificationKind } from "@trace/shared/notifications";
import { type AdminQueue, QUEUE_KIND_LABELS, type QueueReason } from "@trace/shared/admin-dashboard";

// The push queue as an admin sees it (ADR 0038): rows still `pending`, grouped, from one D1 batch of four reads that use
// the pending-rows partial index (`notifications_push_queue_idx`) and the sent-rows one (`notifications_sent_idx`), so the cost
// follows the queue, never the history. Privacy: an automatic alert is named by its kind only; its title and body (they
// name a person's bills and budgets) are never selected. An announcement shows its own title, which an admin wrote.

export const QUEUE_GROUPS_MAX = 50;
const ANNOUNCEMENT_PREFIX = "announcement:".length;

// `quiet_hours` and `daily_cap` only count while the row's time is still ahead; after that it is simply due (the next
// run will decide again). `retry` stays until the row is sent or settled.
const REASON = `case
  when n.push_note = 'retry' then 'retry'
  when n.push_note = 'quiet_hours' and n.deliver_after > ?1 then 'quiet_hours'
  when n.push_note = 'daily_cap' and n.deliver_after > ?1 then 'daily_cap'
  else 'due' end`;

type GroupRow = { kind: NotificationKind; aid: string | null; title: string | null; reason: QueueReason; at: number; people: number };

export async function adminQueue(d1: D1Database, now = Date.now()): Promise<AdminQueue> {
  const [counts, groups, next, last] = await d1.batch([
    d1.prepare(`select ${REASON} as reason, count(*) as n from notifications n where n.push_state = 'pending' group by reason`).bind(now),
    d1
      .prepare(
        `select n.kind as kind, case when n.kind = 'announcement' then substr(n.dedupe_key, ${ANNOUNCEMENT_PREFIX + 1}) end as aid, max(a.title) as title,
                ${REASON} as reason, (coalesce(n.deliver_after, n.created_at) / 60000) * 60000 as at, count(distinct n.user_id) as people
           from notifications n left join announcements a on n.kind = 'announcement' and a.id = substr(n.dedupe_key, ${ANNOUNCEMENT_PREFIX + 1})
          where n.push_state = 'pending'
          group by n.kind, aid, reason, at
          order by at, n.kind, aid
          limit ?2`,
      )
      .bind(now, QUEUE_GROUPS_MAX),
    d1.prepare("select min(deliver_after) as at from notifications where push_state = 'pending' and deliver_after > ?1").bind(now),
    d1.prepare("select max(pushed_at) as at from notifications where push_state = 'sent'"),
  ]);
  const by = new Map(((counts?.results ?? []) as { reason: QueueReason; n: number }[]).map((r) => [r.reason, r.n]));
  return {
    lastPushAt: (last?.results[0] as { at: number | null } | undefined)?.at ?? null,
    counts: { quietHours: by.get("quiet_hours") ?? 0, dailyCap: by.get("daily_cap") ?? 0, retrying: by.get("retry") ?? 0, dueNow: by.get("due") ?? 0 },
    nextAt: (next?.results[0] as { at: number | null } | undefined)?.at ?? null,
    groups: ((groups?.results ?? []) as GroupRow[]).map((g) => ({
      key: `${g.aid ?? g.kind}:${g.reason}:${g.at}`,
      kind: g.kind,
      label: g.kind === "announcement" ? (g.title ?? QUEUE_KIND_LABELS.announcement) : QUEUE_KIND_LABELS[g.kind],
      announcementId: g.aid,
      reason: g.reason,
      people: g.people,
      deliverAt: g.at,
    })),
  };
}
