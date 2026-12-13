import type { D1Database, D1PreparedStatement } from "@cloudflare/workers-types";

// What the notifications cron may make an inbox row for (ADR 0038): four reads sent as one D1 batch. Each takes a JSON
// array of zone facts (one `json_each` parameter, so any number of zones is one bound value) and works out "due" in
// the owner's own day: the zone's date, hour and week are computed by the caller (Intl) and joined here by time zone.
// A candidate is skipped in SQL when its dedupe key already exists, so a run only reads what is new; the unique index
// stays the real guard against two overlapping runs. Native D1 statements, not drizzle: they are meant for a batch.
//
// Facts per zone, by position (json_extract(value, '$[n]')) as each query documents.

/** Most rows one kind may add in a run; the rest wait for the next run (30 minutes). */
export const LIMITS = { bills: 60, budgets: 60, review: 40, recap: 40 } as const;

/**
 * Budgets are looked at only for people who are active: a transaction changed in the last BUDGET_ACTIVE_MS, or a
 * budget of theirs was created or edited then (a lower limit, a new alert percent, rollover switched on). A budget
 * crosses its line only when spending or its own terms move, so an idle person costs two index probes instead of ten
 * budgets and their totals.
 * Twelve runs wide, so a few failed runs lose nothing; the dedupe keys keep a repeat from making a second row.
 */
export const BUDGET_ACTIVE_MS = 6 * 60 * 60 * 1000;

/** Reviews counted per person stop here: "99+" is enough for a digest and bounds the rows read. */
const REVIEW_COUNT_CAP = 100;

/** `payee`, `note`, `category` and `account` are the raw candidates for the title: free text is cleaned by the caller (safeBillName). */
export type BillCandidate = { seriesId: string; userId: string; dueDate: string; amount: number; payee: string | null; note: string | null; category: string | null; account: string | null; whenDue: "t-1" | "t0" };
export type BudgetCandidate = {
  budgetId: string;
  userId: string;
  categoryId: string;
  month: string;
  name: string;
  today: string;
  alertPercent: number;
  /** amount plus what rolled over from last month. */
  limit: number;
  spent: number;
  hasNear: number;
  hasOver: number;
  nearOn: number;
  overOn: number;
};
export type ReviewCandidate = { userId: string; today: string; n: number };
export type RecapCandidate = { userId: string; from: string; to: string; spent: number; previousSpent: number };

/** Zone facts for each query, as arrays: bills [tz, today, tomorrow], budgets [tz, month, prevMonth, today], review [tz, today], recap [tz, from, to, prevFrom, prevTo, weekday]. */
export type Zones = { bills: unknown[][]; budgets: unknown[][]; review: unknown[][]; recap: unknown[][] };

const zoneRows = (columns: string) =>
  `with z(${columns}) as (select ${columns
    .split(", ")
    .map((_, i) => `json_extract(value, '$[${i}]')`)
    .join(", ")} from json_each(?1))`;

const spentIn = (monthExpr: string) =>
  `coalesce((select sum(t.amount) from category_month_totals t where t.user_id = b.user_id and t.month = ${monthExpr} and t.category_id = b.category_id and t.type = 'expense'), 0)`;

/** The statements to send, one per kind that has a zone to look at, in a fixed order with the kind named. */
export function candidateStatements(
  d1: D1Database,
  zones: Zones,
  utc: { yesterday: string; dayAfterTomorrow: string; activeSince: number },
): { kind: "bills" | "budgets" | "review" | "recap"; statement: D1PreparedStatement }[] {
  const out: { kind: "bills" | "budgets" | "review" | "recap"; statement: D1PreparedStatement }[] = [];
  if (zones.bills.length) {
    out.push({
      kind: "bills",
      statement: d1
        .prepare(
          `${zoneRows("tz, today, tomorrow")}
           select r.id as seriesId, r.user_id as userId, r.next_due as dueDate, r.amount as amount,
                  case when r.next_due = z.today then 't0' else 't-1' end as whenDue,
                  r.payee as payee, r.note as note, c.name as category, ta.name as account
             from recurring_series r
             join user_settings s on s.user_id = r.user_id
             join z on z.tz = s.timezone
             left join notification_settings ns on ns.user_id = r.user_id
             left join categories c on c.id = r.category_id
             left join accounts ta on ta.id = r.to_account_id
            where r.auto_post = 0 and r.paused_at is null and r.deleted_at is null and r.next_due is not null
              and r.next_due >= ?2 and r.next_due <= ?3
              and (r.next_due = z.today or r.next_due = z.tomorrow)
              and coalesce(ns.bill_due, 1) = 1
              and not exists (select 1 from notifications n where n.user_id = r.user_id
                    and n.dedupe_key = 'bill:' || r.id || ':' || r.next_due || ':' || case when r.next_due = z.today then 't0' else 't-1' end)
            order by r.next_due, r.id
            limit ?4`,
        )
        .bind(JSON.stringify(zones.bills), utc.yesterday, utc.dayAfterTomorrow, LIMITS.bills),
    });
  }
  if (zones.budgets.length) {
    out.push({
      kind: "budgets",
      statement: d1
        .prepare(
          `${zoneRows("tz, month, prev, today")}
           select k.*, c.name as name,
                  exists (select 1 from notifications n where n.user_id = k.userId and n.dedupe_key = 'budget:' || k.budgetId || ':' || k.month || ':near') as hasNear,
                  exists (select 1 from notifications n where n.user_id = k.userId and n.dedupe_key = 'budget:' || k.budgetId || ':' || k.month || ':over') as hasOver
             from (
               select b.id as budgetId, b.user_id as userId, b.category_id as categoryId, b.month as month, z.today as today,
                      b.alert_percent as alertPercent,
                      b.amount + case when b.rollover = 1
                        then max(coalesce(p.amount, 0) - ${spentIn("z.prev")}, 0) else 0 end as "limit",
                      ${spentIn("b.month")} as spent,
                      coalesce(ns.budget_near, 1) as nearOn, coalesce(ns.budget_over, 1) as overOn
                 from z
                 join user_settings s on s.timezone = z.tz
                  and (exists (select 1 from transactions t where t.user_id = s.user_id and t.updated_at > ?3)
                    or exists (select 1 from budgets e where e.user_id = s.user_id and e.updated_at > ?3))
                 join budgets b on b.user_id = s.user_id and b.month = z.month and b.deleted_at is null and b.active = 1
                 left join budgets p on b.rollover = 1 and p.user_id = b.user_id and p.category_id = b.category_id and p.month = z.prev and p.deleted_at is null
                 left join notification_settings ns on ns.user_id = b.user_id) k
             join categories c on c.id = k.categoryId and c.deleted_at is null
            where (k.spent > k."limit" and k.overOn = 1 and hasOver = 0)
               or (k.spent <= k."limit" and k."limit" > 0 and k.nearOn = 1 and hasNear = 0 and k.spent * 100 >= k.alertPercent * k."limit")
            order by k.userId, k.budgetId
            limit ?2`,
        )
        .bind(JSON.stringify(zones.budgets), LIMITS.budgets, utc.activeSince),
    });
  }
  if (zones.review.length) {
    out.push({
      kind: "review",
      statement: d1
        .prepare(
          `${zoneRows("tz, today")}
           select * from (
             select s.user_id as userId, z.today as today,
                    (select count(*) from (select 1 from transactions t where t.user_id = s.user_id and t.review_status = 'unreviewed' and t.deleted_at is null limit ${REVIEW_COUNT_CAP}))
                    + (select count(*) from (select 1 from captures c where c.user_id = s.user_id and c.status = 'pending' limit ${REVIEW_COUNT_CAP})) as n
               from z
               join user_settings s on s.timezone = z.tz
               left join notification_settings ns on ns.user_id = s.user_id
              where coalesce(ns.review_digest, 1) = 1
                and not exists (select 1 from notifications n where n.user_id = s.user_id and n.dedupe_key = 'review:' || z.today))
            where n > 0
            order by userId
            limit ?2`,
        )
        .bind(JSON.stringify(zones.review), LIMITS.review),
    });
  }
  if (zones.recap.length) {
    out.push({
      kind: "recap",
      statement: d1
        .prepare(
          `${zoneRows("tz, from_date, to_date, prev_from, prev_to, weekday")}
           select * from (
             select s.user_id as userId, z.from_date as "from", z.to_date as "to",
                    (select count(*) from transactions t where t.user_id = s.user_id and t.deleted_at is null and t.local_date >= z.from_date and t.local_date <= z.to_date) as n,
                    (select coalesce(sum(t.amount), 0) from transactions t where t.user_id = s.user_id and t.deleted_at is null and t.type = 'expense' and t.local_date >= z.from_date and t.local_date <= z.to_date) as spent,
                    (select coalesce(sum(t.amount), 0) from transactions t where t.user_id = s.user_id and t.deleted_at is null and t.type = 'expense' and t.local_date >= z.prev_from and t.local_date <= z.prev_to) as previousSpent
               from z
               join user_settings s on s.timezone = z.tz and s.week_starts_on = z.weekday
               left join notification_settings ns on ns.user_id = s.user_id
              where coalesce(ns.weekly_recap, 1) = 1
                and not exists (select 1 from notifications n where n.user_id = s.user_id and n.dedupe_key = 'recap:' || z.from_date))
            where n > 0
            order by userId
            limit ?2`,
        )
        .bind(JSON.stringify(zones.recap), LIMITS.recap),
    });
  }
  return out;
}
