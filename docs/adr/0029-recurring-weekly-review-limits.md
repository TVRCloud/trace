# 0029. Recurring transactions, weekly review and spend limits

- Status: Accepted
- Date: 2026-12-09

## Context

Issues #41 (recurring transactions and bill reminders) and #42 (weekly review, daily and weekly spend limit). The old app mixed recurring series into transaction rows. Trace has one cron (every 30 minutes, `apps/api/src/jobs`, empty so far), a 10 ms CPU limit per request, and no push yet (#50).

## Decision

**Recurring (#41)**
- A table `recurring_series`: user, type (expense, income, transfer), amount, account (and to-account), category, note, repeat rule (every N days, weeks, months or years, with weekday or day of month), start date, optional end date, `next_due` (a local date in the person's time zone), `auto_post`, `paused_at`, timestamps, soft delete.
- An occurrence is an ordinary transaction with `recurring_id` and `recurring_date`; a unique index on (series, date) makes posting idempotent, so a retry or a second cron run cannot add it twice. Source `recurring` joins `manual`, `sms`, `notification`.
- Posting: the cron posts due occurrences of `auto_post` series (up to 12 missed ones, oldest first, so a long gap cannot blow the CPU limit). A series without `auto_post` shows as "Due" in the apps (Overview, Plan); one tap adds it, another skips it. Editing a series changes future occurrences only.
- Reminders: until push exists (#50) a bill is a visible "Due this week" list on Overview and Plan, and the app's existing alert poll can notify. No FCM.
- Phase 2: link a captured payment to a due series so the same bill is not booked twice.

**Weekly review and limits (#42)**
- Spend limits are two nullable columns on `user_settings` (`daily_limit`, `weekly_limit`, paise). Overview shows what is left today and this week.
- The weekly review is derived, never stored: `GET /api/insights/weekly?week=YYYY-MM-DD` (a week start) returns spent and income, the change against the week before, the top categories, the three largest payments, days over the daily limit and budgets near their limit, from one D1 batch. Weeks follow the person's week start and time zone.

## Consequences

- Nothing silent: auto-post is a choice made per series, off by default.
- The cron needs a job per feature in `runScheduledJobs`, each checked against local time.
- Migration 0009 (two `user_settings` columns) and 0010 (series table, two `transactions` columns) are additive, so nothing changes for existing users.
- A skipped occurrence is not kept as a record: the series just moves on.
- A series made with a start date in the past begins at the first occurrence from today; it does not post what came before.
- Posted rows keep `source = manual` (the sources are not a database check, but the apps read them): the series link is `recurring_id`.

## Update 2026-12-10: the cron queue

- The cron reads its queue from the partial index on `(next_due, id)` in that order. "Due" is judged per owner's time zone inside the query: a date up to yesterday (UTC) is due everywhere; for today and tomorrow one small read finds the zones involved and the query compares with each zone's own day. A series that is not due yet is neither read nor written (it used to get `updated_at` touched to move it to the back).
- A series whose account was deleted or archived, or whose category was deleted, gets `blocked_reason` (`account`, `category`) and leaves the queue; one whose post fails gets `failed`, so it cannot fail every run. It stays due for a tap. An edit, a successful tap, or restoring the account clears it. The API returns it as `blocked`.
- A run sends at most 40 D1 queries (D1 Free: 50 per invocation; a batch counts as one). Each series is one batch of its catch-up inserts plus one move-on update.

