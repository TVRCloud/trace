# 0035. Budgets repeat until they are ended

- Status: Accepted
- Date: 2026-12-11

## Context

Budgets are rows per (user, category, month) (issue #22). A new month started with no budgets, so every month the person had to add each budget again, and the Overview's Budgets tile and the weekly review showed nothing until they did. The old app's budgets were standing limits: a budget applied until it was removed. People expect "₹8,000 for food" to keep holding next month.

There is no budgets ADR before this one, and no `ended` column. The options were: a new `ended_at`/`until` column (a migration, plus every read working out which months a row covers), a cron that copies budgets at each month start (a job per user per month, time zones, and the 50-query cron budget), or filling a month lazily on its first read.

## Decision

- **A budget repeats until it is deleted.** The first read of a month (`GET /api/budgets?month=`, and the Overview through `budgetSummary`) that has no budget row at all, live or deleted, copies the live budgets of the latest earlier month that has any row into it: new rows with new ids, the same amount, warning level, rollover and pause. Budgets whose category is deleted or archived are left out.
- **Deleting is how a budget ends; deleted rows mark a month as decided.** Deleting a budget in a month means later months no longer get it. A month whose budgets were all deleted keeps its deleted rows, so it is never filled again, and the months after it copy nothing from it until the person adds a budget again (which then repeats from there). No new column and no migration: the soft-deleted rows the app already keeps (Undo) carry the meaning.
- **Only the person's current month is filled,** in their time zone (`user_settings.timezone`, default Asia/Kolkata). Browsing an empty past or future month reads empty and writes nothing; a cheap check (the month is current somewhere between UTC-12 and UTC+14) skips even the extra read. A change made this month still reaches next month, and an old month is never rewritten.
- **Cost and safety:** a month that has budgets reads exactly as before (four reads). The current month, when empty, adds one read batch (the person's time zone, and the live rows of the latest month at or before it that has any row, with their categories), and only when copying one write batch: the first INSERT is an `INSERT … SELECT … WHERE NOT EXISTS` (any row, live or deleted, for the person and month), then `GUARD_MISSED` (ADR 0032), then the other INSERTs and the month read back. A batch is one transaction, so nothing lands between its statements: a copy by another request, or a budget the person deleted in that month, between the read and the write stops the whole copy, and the month is read back as it is.
- **Rollover keeps working:** the copied row has the same `rollover`, and `carried` still comes from last month's row for the same category; after a gap of months there is no last-month row and nothing carries, as before.

## Consequences

- A person sets budgets once; each new month has them on first open, on the web, Android and the Overview.
- "Stop budgeting food from March" is a delete in March. Only the current month is ever filled, so a delete always reaches the next month.
- A month the person never opened while it was current stays empty (it is in the past by the time they look). The next current month copies from the latest month that has rows, so the budgets still continue.
- D1 tests: `budgets-carry.d1.test.ts` (December to January, once only, concurrent reads, ended budgets, past and future months, the person's time zone, a deleted row landing between the read and the write).
