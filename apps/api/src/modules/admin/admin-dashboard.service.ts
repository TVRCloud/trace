import type { D1Database } from "@cloudflare/workers-types";
import type { AdminDashboard, DayCount } from "@trace/shared/admin-dashboard";

// The admin dashboard's numbers (ADR 0021): one D1 batch (one subrequest) of eight small reads, none of which writes.
// Every per-day series reads a bounded window (30 or 14 UTC days) through an index made for it: sign-ups by
// `user_created_idx`, pushes sent by `notifications_sent_idx`, inbox-only rows (skipped or failed) by `notifications_inbox_only_idx`
// (migration 0021). The rest is `count(*)` over small sets: people (one entry per account), devices (one per phone),
// the waiting queue (a partial index of pending rows only), and `capture_formats` (capped at 5,000 rows).

const DAY = 86_400_000;

/** The UTC date of the day number `day` (days since 1970). */
const dateOf = (day: number) => new Date(day * DAY).toISOString().slice(0, 10);

/** The last `days` UTC days up to and including today's, oldest first, as day numbers. */
export function lastDays(now: number, days: number): number[] {
  const today = Math.floor(now / DAY);
  return Array.from({ length: days }, (_, i) => today - (days - 1 - i));
}

type DayRow = { d: number; n: number };

/** Fills every day of the window, with zero where the query found none. */
function fill(days: number[], rows: readonly DayRow[]): DayCount[] {
  const by = new Map(rows.map((r) => [r.d, r.n]));
  return days.map((d) => ({ date: dateOf(d), count: by.get(d) ?? 0 }));
}

export async function adminDashboard(d1: D1Database, now = Date.now()): Promise<AdminDashboard> {
  const days30 = lastDays(now, 30);
  const days14 = lastDays(now, 14);
  const since30 = (days30[0] ?? 0) * DAY;
  const since14 = (days14[0] ?? 0) * DAY;
  const [people, signups, devices, sent, inboxOnly, pending, shapes, config] = await d1.batch([
    d1.prepare('select count(*) as n from "user"'),
    d1.prepare('select created_at / 86400000 as d, count(*) as n from "user" where created_at >= ?1 group by d').bind(since30),
    d1.prepare(
      `select count(*) as devices, count(distinct e.user_id) as people
         from push_endpoints e join session s on s.id = e.session_id
        where e.kind = 'fcm' and s.expires_at > ?1`,
    ).bind(now),
    d1.prepare("select pushed_at / 86400000 as d, count(*) as n from notifications where push_state = 'sent' and pushed_at >= ?1 group by d").bind(since14),
    d1.prepare("select created_at / 86400000 as d, count(*) as n from notifications where push_state in ('skipped', 'failed') and created_at >= ?1 group by d").bind(since14),
    d1.prepare("select count(*) as n from notifications where push_state = 'pending'"),
    d1.prepare("select count(*) as n from capture_formats"),
    d1.prepare('select c.updated_at as at, u.id as id, u.name as name, u.email as email from app_config c left join "user" u on u.id = c.updated_by order by c.updated_at desc limit 1'),
  ]);
  const one = <T>(r: { results: unknown[] } | undefined) => (r?.results[0] ?? null) as T | null;
  const signupSeries = fill(days30, (signups?.results ?? []) as DayRow[]);
  const sentSeries = fill(days14, (sent?.results ?? []) as DayRow[]);
  const inboxSeries = fill(days14, (inboxOnly?.results ?? []) as DayRow[]);
  const phones = one<{ devices: number; people: number }>(devices);
  const change = one<{ at: number; id: string | null; name: string | null; email: string | null }>(config);
  return {
    people: { total: one<{ n: number }>(people)?.n ?? 0, newLast7: signupSeries.slice(-7).reduce((sum, s) => sum + s.count, 0), signupsLast30: signupSeries },
    push: { devices: phones?.devices ?? 0, peopleWithPush: phones?.people ?? 0 },
    notifications: {
      sentLast14: sentSeries.map((s, i) => ({ date: s.date, sent: s.count, inboxOnly: inboxSeries[i]?.count ?? 0 })),
      pending: one<{ n: number }>(pending)?.n ?? 0,
    },
    // capture_formats keeps a running count with first and last seen, never one count per day: no series to plot.
    unmatched: { shapes: one<{ n: number }>(shapes)?.n ?? 0, messagesLast14: [] },
    lastConfigChange: change ? { at: change.at, by: change.id ? { id: change.id, name: change.name ?? "", email: change.email ?? "" } : null } : null,
  };
}
