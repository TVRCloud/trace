# Wave 3: money plan v2 (ADR 0036 v2), research and plan

Status: plan for the owner, no code yet. Date: 2026-12-13.
Scope: the monthly totals rollup, Trends (#49), a month start day, the cash check, refunds, leftover carry-over and the "last month's income" basis. Builds on [ADR 0036](../adr/0036-spending-split.md), [ADR 0033](../adr/0033-account-balance-rollup.md), [ADR 0035](../adr/0035-budgets-repeat-until-ended.md), [ADR 0037](../adr/0037-navigation-four-tabs.md) and [50-30-20-budget.md](50-30-20-budget.md) (sections 3.6 to 3.9).

## Summary

- **Rollup by calendar month, never rebuilt.** Two tables (`category_month_totals`, `transfer_month_totals`) kept by six triggers on `transactions`, like `account_balances`. Keys are calendar months (`substr(local_date, 1, 7)`). A custom month start day is put together at read time: each period is one month's rollup plus or minus a few days read from `transactions`. Changing the start day therefore rebuilds nothing.
- **Trends** is one screen under Plan (`/plan/trends` on web and Android). It has one stacked bar chart (needs, wants, saved, not sorted, with an income tick), a category table against the average, and the top payees. One endpoint, `GET /api/insights/trends?months=6|12`, makes about 6 statements in one batch, reads about 600 to 1,500 rows and uses under 1 ms of Worker CPU.
- **The web chart is hand-drawn SVG.** No chart library, so it adds 0 KB to the entry chunk. It lives in the Trends route chunk, which is split automatically. Android draws the same chart with a `CustomPainter`.
- **The month start day** is `user_settings.month_starts_on`, 1 to 31, clamped in short months. A period is labelled by a fixed rule: start days 1 to 15 take the month the period starts in, start days 16 to 31 take the next month. One shared `periods.ts` and its Dart mirror are pinned by one golden file. It lands in one release across budgets, Plan, Home, the weekly recap, the ADR 0035 carry-forward and Trends.
- **Refunds** are an income row in a spending category, and they count as negative spend in that category. No schema change.
- **Cash check:** spending-account cash against card statement dues plus bills before the next period starts.
- **Carry-over:** last period's positive leftover, frozen when the person taps, is added to this period's plan.
- **Three releases:** 3a rollup and Trends, 3b month start day, 3c refunds, cash check, carry-over and income basis. Each release is split into server, web and Android tasks so Sonnet agents can work in parallel by folder.

---

## 1. What good apps do (web research)

Sources were fetched on 2026-12-13. "3P" marks a third-party source or user feedback. Monarch's and BudgetBakers' help pages refuse automated fetches, so claims about them rest on search snippets.

### 1a. Trends and analytics

| App | Main view | Tables, averages, payees |
|---|---|---|
| YNAB | Spending Trends: bar graph by category group over a date range, drill-down to transactions ([help](https://support.ynab.com/en_us/spending-trends-H1inlhzAc.md)) | Income v Expense: month-by-month table with an overall average and total; mobile shows a fixed 6-month snapshot ([help](https://support.ynab.com/en_us/income-v-expense-Byu1BYWRq.md)) |
| Monarch | Reports: Cash Flow, Spending and Income tabs; Sankey, trend bars, pie, treemap ([help](https://help.monarch.com/hc/en-us/articles/21846787088916-Using-Reports)) | Groups by category, group or merchant; monthly progress report with top categories |
| Lunch Money | Trends: income vs expenses over time, free period picker ([help](https://support.lunchmoney.app/home/trends)) | Savings rate = (income − expenses) / income; lists by merchant and category against budget; top 3 expenses a month |
| Actual Budget | Cash flow graph, spending analysis, summary card with a monthly average ([docs](https://actualbudget.org/docs/reports/), [custom reports](https://actualbudget.org/docs/reports/custom-reports)) | Split by category, group, payee, account or month |
| Copilot | Cash Flow tab; the dashboard spending graph leaves out recurrings ([cash flow](https://help.copilot.money/en/articles/9682232-cash-flow-tab-overview), [dashboard](https://help.copilot.money/en/articles/6045480-dashboard-tab)) | |
| Jupiter | Spends as a pie with insights, self-transfers left out; month by month only (3P, [community](https://community.jupiter.money/t/revamped-spends-tracking-on-jupiter/43196)) | |
| CRED | Monthly outflow by category (3P, [cardtrail](https://cardtrail.in/basics/credit-card-spend-tracking-apps-india/)) | |

Simplifi, PocketGuard, Fi and Axio publish no chart details.

**Takeaways for Trends.** The usual shape is one chart per period plus a category breakdown. Merchants and payees are first-class. Savings rate is shown as a number, not a chart. Averages come as one overall figure, not 3/6/12-month toggles. Self-transfers must stay out of spending. Trends follows all of this, and it keeps its own rule of one chart and no pies.

### 1b. Custom month start

| App | Behaviour |
|---|---|
| YNAB, Monarch, Copilot, Simplifi | Calendar months only. Simplifi has an open request ([community](https://community.simplifimoney.com/discussion/comment/9033/)); YNAB months cannot be re-dated (3P, [finny](https://getfinny.app/blog/budget-apps-custom-month-start)) |
| Wallet by BudgetBakers | "Initial day of the month" moves both budgets and statistics ([help](https://support.budgetbakers.com/hc/en-us/articles/12212663489298-Setup-Initial-day-of-the-month)). With a start day of 28, a user saw the wrong month treated as current (3P, [uservoice](https://wallet.uservoice.com/forums/195072-general/suggestions/46630117-couple-of-sugguest)) |
| Finary | Start day 25 runs from the 25th to the 24th ([help](https://help.finary.com/en/articles/11501870-set-a-custom-date-range-for-my-budget)) |
| Lunch Money | Shipped custom periods once, with bugs on start days 29 to 31 ([bug](https://feedback.lunchmoney.app/bugs/p/v2-issues-with-custom-monthly-budgets-starting-on-day-29-30-and-31)) |
| Emma (UK) | Payday periods, reset on the working day before a weekend payday ([blog](https://emma-app.com/blog/new-in-emma-custom-budgeting-periods-that-match-your-payday)) |
| Goodbudget, Origin | Goodbudget can change the period but refills don't move ([help](https://goodbudget.com/help/budgeting-with-goodbudget/change-budget-period/)); Origin doesn't support it ([help](https://support.useorigin.com/hc/en-us/articles/37109399937933-Can-I-customize-the-start-of-the-budget-month)) |

**Takeaways.** Where a start day exists, it is one setting that moves everything: budgets and statistics. The bugs in the field are "which month owns this period" and days 29 to 31. Trace needs one label rule, one shared function with golden tests, and explicit test cases for 29, 30, 31 and leap years.

### 1c. Refunds

- YNAB: a refund is an inflow to the original spending category, not income ([help](https://support.ynab.com/en_us/credit-card-refunds-and-returns-H1J7qDWkj.md)).
- Copilot: put the refund in the original category so it offsets spending. Optionally redate it to the purchase month ([help](https://help.copilot.money/en/articles/5325170-refund-and-reimbursement-transactions)).
- Lunch Money: users complain that summaries don't net refunds, and that a negative category pushes "% of total" past 100% (3P, [feedback](https://feedback.lunchmoney.app/overview/p/period-summary-calculations-on-overview-page-should-include-refunds-and-reimburs)). Simplifi has a refund tracker for expected refunds.
- No major app links a refund to its original transaction automatically. Matching means the same category, done by hand.

**Takeaway.** Count a refund as negative spend in its category, net it in every total, and test that the totals net it.

### 1d. Rollover

- YNAB: what is left stays in the category. A cash overspend resets to 0 and comes out of Ready to Assign ([help](https://support.ynab.com/en_us/when-the-month-rolls-over-a-guide-rkyyd6qC9.md)).
- Monarch: per category, rollover + planned − actual ([help](https://help.monarch.com/hc/en-us/articles/4411119762196-Rollover-Budgets)).
- Copilot: a first month for rollovers is set; over and under both carry, and it can be turned off per category ([help](https://help.copilot.money/en/articles/3790828-budget-rollovers)).
- Simplifi: per planned-spending series, with a deficit carried and an opening rollover field ([help](https://support.simplifi.quicken.com/en/articles/9029030-using-rollover-in-planned-spending)).
- Lunch Money: per category, carry to nothing, the same category, or a pool ([glossary](https://support.lunchmoney.app/guides/budgeting/reference-glossary)).

**Takeaway.** Rollover is opt-in. Most apps carry overspending as a negative; YNAB doesn't, and absorbs it. Trace already has per-budget rollover that never goes below zero. The new plan-level carry-over follows the same calm rule: positive only.

### 1e. Cash check before payday

- Simplifi: spending plan = income − bills − subscriptions − savings goals; projected cash flow up to 12 months ([plan](https://support.simplifi.quicken.com/en/articles/4212702-understanding-your-spending-plan), [projected](https://quicken.com/features/projected-cashflow)).
- PocketGuard: Leftover = income − bills − goals, per day over the days left ([help](https://pocketguard.com/help/leftover/), 3P on the formula).
- Copilot: the Upcoming list and the Recurrings tab show what is paid and what is left this month ([recurrings](https://help.copilot.money/en/articles/9778259-recurrings-tab-overview)).
- Monarch: forecasting from accounts and recurring merchants ([help](https://help.monarch.com/hc/en-us/articles/48344305092244-Forecasting-in-Monarch)).

**Takeaway.** Every app's answer is a balance, or income, minus recurring bills still unpaid. None of them asks the separate question "does the bank cover what's due before payday". Trace keeps Left to spend (plan) and the cash check (balances) as two separate questions, as ADR 0036 decided.

---

## 2. Rollup design

### 2.1 Granularity: calendar months, periods assembled at read time

| Option | Rebuild on start-day change | Trigger complexity | Rows read for 12 periods | Verdict |
|---|---|---|---|---|
| Daily keys (`local_date`) | None | Low | ~1,500 to 4,000 (close to raw transactions) | Saves too little |
| Period keys (trigger reads `month_starts_on`) | Yes, per user (atomic but real) | High: clamp and label maths in SQL, a settings read inside every trigger, a third copy of the period rule beside TS and Dart | ~600 | Fragile |
| **Calendar month keys plus edge slices** | **None** | **Low (like ADR 0033)** | ~600 plus 10 to 50% of the raw rows, depending on the start day | **Chosen** |

How a period is assembled. Take start day `s` and call the period that starts in month M "period M". Split every calendar month at its clamped start day `c` into a head `H = [01, c−1]` and a tail `T = [c, end]`. Period M is `T(M) + H(M+1)`. Because `rollup(M) = H(M) + T(M)`, there are two ways to compute it:

- read the tails from raw transactions: `period M = T(M) + rollup(M+1) − T(M+1)`; or
- read the heads: `period M = rollup(M) − H(M) + H(M+1)`.

The server picks whichever reads fewer days: tails when `s > 16`, heads otherwise. For s = 25 that is 7 days of raw rows a month (about 23%); for s = 5 it is 4 days (about 13%); s = 16 is the worst case at about 50%. With s = 1 nothing is read from raw. Edge slices are one grouped statement over the date ranges, served by `transactions_user_date_idx`.

The current period's day-level figures (Plan, budgets, Home, weekly recap) keep reading `transactions` directly for at most about 31 days, as v1 does. The rollup serves multi-period reads: Trends, the 3-month income average, "last month's income", and later the account page's months.

### 2.2 DDL (migration `0018_month_totals.sql`)

CREATE and triggers only. `transactions` is never rebuilt, so the ADR 0033 balance triggers survive.

```sql
-- Monthly totals rollup (ADR 0036 v2). Cache only (performance rule 8): transactions stay the source of truth.
-- Calendar months; a custom month start day is assembled at read time, so changing it rebuilds nothing.
CREATE TABLE `category_month_totals` (
  `user_id` text NOT NULL REFERENCES `user`(`id`) ON DELETE CASCADE,
  `month` text NOT NULL,                 -- substr(local_date, 1, 7)
  `category_id` text NOT NULL,           -- no FK: categories are never hard-deleted; joined at read time
  `account_id` text NOT NULL,            -- no FK: an account is hard-deleted only with no live rows (n = 0 rows are ignored)
  `type` text NOT NULL,                  -- expense | income (an income row in a spending category is a refund, 3c)
  `amount` integer NOT NULL DEFAULT 0,
  `n` integer NOT NULL DEFAULT 0,
  PRIMARY KEY (`user_id`, `month`, `category_id`, `account_id`, `type`)
) WITHOUT ROWID;
--> statement-breakpoint
CREATE TABLE `transfer_month_totals` (
  `user_id` text NOT NULL REFERENCES `user`(`id`) ON DELETE CASCADE,
  `month` text NOT NULL,
  `account_id` text NOT NULL,
  `to_account_id` text NOT NULL,
  `amount` integer NOT NULL DEFAULT 0,
  `n` integer NOT NULL DEFAULT 0,
  PRIMARY KEY (`user_id`, `month`, `account_id`, `to_account_id`)
) WITHOUT ROWID;
```

- `WITHOUT ROWID` with the natural key stores the row in the primary-key b-tree. No second index is needed, and a range read on `(user_id, month)` is a primary-key prefix search.
- Only `user_id` has a foreign key, so `schema-cascade.test.ts` passes and an account delete takes the person's rows with it. Leaving out FKs on category and account saves a lookup per trigger write.
- `account_id` stays in the key because the engine needs the paying account for savings shuffles (`isSavingsShuffle`) and, later, the per-account months.
- Drizzle schema: add both to `packages/db/src/schema/app.ts`, with `primaryKey` and `.withoutRowid()` if drizzle-kit supports it; otherwise hand-write the migration, as 0013 and 0017 were. Bump `_journal.json` either way.

### 2.3 Triggers (six, in the same migration)

Rules carried from 0013: removals only `UPDATE` (never insert), so the user-delete cascade cannot re-create a row; adds use `INSERT … ON CONFLICT DO UPDATE`. A `WHEN` clause skips updates that change nothing relevant, such as a payee or note edit (SQLite fires `UPDATE OF col` whenever the column is in the SET list, even if its value is unchanged).

```sql
CREATE TRIGGER `transactions_cmt_insert` AFTER INSERT ON `transactions`
  WHEN new.deleted_at IS NULL AND new.type <> 'transfer'
BEGIN
  INSERT INTO category_month_totals (user_id, month, category_id, account_id, type, amount, n)
    SELECT new.user_id, substr(new.local_date, 1, 7), new.category_id, new.account_id, new.type, new.amount, 1 WHERE true
    ON CONFLICT(user_id, month, category_id, account_id, type) DO UPDATE SET amount = amount + excluded.amount, n = n + 1;
END;
--> statement-breakpoint
CREATE TRIGGER `transactions_cmt_update`
  AFTER UPDATE OF type, amount, account_id, category_id, local_date, deleted_at ON `transactions`
  WHEN old.type IS NOT new.type OR old.amount IS NOT new.amount OR old.account_id IS NOT new.account_id
    OR old.category_id IS NOT new.category_id OR old.local_date IS NOT new.local_date OR old.deleted_at IS NOT new.deleted_at
BEGIN
  UPDATE category_month_totals SET amount = amount - old.amount, n = n - 1
   WHERE user_id = old.user_id AND month = substr(old.local_date, 1, 7) AND category_id = old.category_id
     AND account_id = old.account_id AND type = old.type
     AND old.deleted_at IS NULL AND old.type <> 'transfer';
  INSERT INTO category_month_totals (user_id, month, category_id, account_id, type, amount, n)
    SELECT new.user_id, substr(new.local_date, 1, 7), new.category_id, new.account_id, new.type, new.amount, 1
     WHERE new.deleted_at IS NULL AND new.type <> 'transfer'
    ON CONFLICT(user_id, month, category_id, account_id, type) DO UPDATE SET amount = amount + excluded.amount, n = n + 1;
END;
--> statement-breakpoint
CREATE TRIGGER `transactions_cmt_delete` AFTER DELETE ON `transactions`
  WHEN old.deleted_at IS NULL AND old.type <> 'transfer'
BEGIN
  UPDATE category_month_totals SET amount = amount - old.amount, n = n - 1
   WHERE user_id = old.user_id AND month = substr(old.local_date, 1, 7) AND category_id = old.category_id
     AND account_id = old.account_id AND type = old.type;
END;
--> statement-breakpoint
CREATE TRIGGER `transactions_tmt_insert` AFTER INSERT ON `transactions`
  WHEN new.deleted_at IS NULL AND new.type = 'transfer'
BEGIN
  INSERT INTO transfer_month_totals (user_id, month, account_id, to_account_id, amount, n)
    SELECT new.user_id, substr(new.local_date, 1, 7), new.account_id, new.to_account_id, new.amount, 1 WHERE true
    ON CONFLICT(user_id, month, account_id, to_account_id) DO UPDATE SET amount = amount + excluded.amount, n = n + 1;
END;
--> statement-breakpoint
CREATE TRIGGER `transactions_tmt_update`
  AFTER UPDATE OF type, amount, account_id, to_account_id, local_date, deleted_at ON `transactions`
  WHEN old.type IS NOT new.type OR old.amount IS NOT new.amount OR old.account_id IS NOT new.account_id
    OR old.to_account_id IS NOT new.to_account_id OR old.local_date IS NOT new.local_date OR old.deleted_at IS NOT new.deleted_at
BEGIN
  UPDATE transfer_month_totals SET amount = amount - old.amount, n = n - 1
   WHERE user_id = old.user_id AND month = substr(old.local_date, 1, 7) AND account_id = old.account_id
     AND to_account_id = old.to_account_id AND old.deleted_at IS NULL AND old.type = 'transfer';
  INSERT INTO transfer_month_totals (user_id, month, account_id, to_account_id, amount, n)
    SELECT new.user_id, substr(new.local_date, 1, 7), new.account_id, new.to_account_id, new.amount, 1
     WHERE new.deleted_at IS NULL AND new.type = 'transfer'
    ON CONFLICT(user_id, month, account_id, to_account_id) DO UPDATE SET amount = amount + excluded.amount, n = n + 1;
END;
--> statement-breakpoint
CREATE TRIGGER `transactions_tmt_delete` AFTER DELETE ON `transactions`
  WHEN old.deleted_at IS NULL AND old.type = 'transfer'
BEGIN
  UPDATE transfer_month_totals SET amount = amount - old.amount, n = n - 1
   WHERE user_id = old.user_id AND month = substr(old.local_date, 1, 7) AND account_id = old.account_id
     AND to_account_id = old.to_account_id;
END;
```

How every write path is covered:

| Write | Triggers that fire | Rollup effect |
|---|---|---|
| Create (API, cron, capture sync, Review resolve) | `*_insert` | +amount, +1 |
| Edit amount, type (expense ↔ income ↔ transfer), category, account, to account, date across a month | `*_update` (both tables, each guarded by type) | −old row, +new row; a type change to or from transfer moves between tables |
| Payee, note or review status edit | none (the WHEN clause skips it) | 0 writes |
| Soft delete (`deleted_at` set) | `*_update` | −old only |
| Restore (`deleted_at` cleared) | `*_update` | +new only |
| Repeated delete (already deleted) | `*_update`, but `old.deleted_at IS NOT new.deleted_at` is false when the value is unchanged | nothing |
| Hard delete of a live row (user-delete cascade) | `*_delete` | −old (the rows go with the user anyway) |
| Hard delete of a soft-deleted row (account delete clean-up) | `*_delete` WHEN false | nothing |

`ON CONFLICT … DO UPDATE` needs the `SELECT … WHERE true` form in triggers; 0013 already uses it, and wrangler applies it correctly.

### 2.4 Backfill (same file, after the triggers)

```sql
INSERT OR REPLACE INTO category_month_totals (user_id, month, category_id, account_id, type, amount, n)
SELECT user_id, substr(local_date, 1, 7), category_id, account_id, type, sum(amount), count(*)
  FROM transactions WHERE deleted_at IS NULL AND type <> 'transfer'
 GROUP BY user_id, substr(local_date, 1, 7), category_id, account_id, type;
--> statement-breakpoint
INSERT OR REPLACE INTO transfer_month_totals (user_id, month, account_id, to_account_id, amount, n)
SELECT user_id, substr(local_date, 1, 7), account_id, to_account_id, sum(amount), count(*)
  FROM transactions WHERE deleted_at IS NULL AND type = 'transfer'
 GROUP BY user_id, substr(local_date, 1, 7), account_id, to_account_id;
```

The order is triggers first, then backfill, as in 0013: a write landing in between is upserted by its trigger and then replaced by the full recount. The backfill reads every transaction once (a one-time cost) and writes one row per group.

### 2.5 Cost per write against D1 Free

D1 Free allows 5 million rows read and 100,000 rows written a day, 5 GB of storage, and 50 queries per Worker invocation ([pricing](https://developers.cloudflare.com/d1/platform/pricing/), [limits](https://developers.cloudflare.com/d1/platform/limits/)). Index entries count as rows written.

| Write | Rows written today (transaction + 7 indexes + balances) | Added by the rollup |
|---|---|---|
| Create expense or income | ~9 | +1 |
| Create transfer | ~10 | +1 |
| Edit amount, category, date or account | ~4 to 9 | +2 |
| Payee or note edit | ~2 to 3 | 0 |
| Soft delete or restore | ~3 to 4 | +1 |

That is roughly 10 to 20% more rows written per write, and no Worker CPU: triggers run inside D1. At about 11 rows per create, the free daily write budget still covers about 9,000 creates a day. Rows read per trigger: one primary-key probe per upsert. The test confirms the exact numbers with `meter()`, and they go into ADR 0036's consequences.

Size: about 15 categories × 2 to 3 accounts × 2 types gives about 40 to 60 rows a month per person, so 12 months is about 600 rows read, flat as history grows.

### 2.6 Recount test (`apps/api/src/modules/insights/month-totals.d1.test.ts`)

- `startD1()` with every migration. Assert the six new trigger names and the three ADR 0033 balance triggers exist in `sqlite_master`.
- Seed 2 users, 4 accounts each (bank, card, savings counting as savings, cash), and expense and income categories with subcategories.
- Run 500 operations from a seeded PRNG (mulberry32 with a fixed seed, printed on failure), through the real service functions where they exist and raw SQL otherwise:
  - create expense, income or transfer on random dates across 4 months;
  - edit amount, type (including to and from transfer, which moves the row between tables), category, account and to-account;
  - edit `local_date` across a month boundary;
  - edit payee only (expect 0 rollup writes);
  - soft delete, delete again, restore;
  - capture resolve and a recurring post (cron path);
  - an account delete with only deleted rows;
  - a user delete in the middle (expect no rows left for that user).
- After **every** step, compare both tables with a full recount: the recount `GROUP BY` against the rollup rows where `n <> 0 OR amount <> 0`, diffed both ways with `EXCEPT`. Also assert that no row has `n < 0`.
- Period assembly test (`trends.d1.test.ts`): for start days {1, 2, 5, 15, 16, 17, 25, 28, 29, 30, 31} and a leap February, assert that each assembled period's totals equal a direct raw sum over `[periodStart, periodEnd]`.
- Meter: rows written per create equal the expected count, and a Trends read of 12 months with 3,000 seeded transactions reads under 2,000 rows.

### 2.7 `rollup:check` (read-only, production)

`apps/api/scripts/rollup-check.sql` plus a package script, `"rollup:check": "XDG_CONFIG_HOME=\"$PWD/../../.cloudflare\" wrangler d1 execute trace-db --remote --file scripts/rollup-check.sql"`. It runs only SELECTs:

```sql
WITH recount AS (
  SELECT user_id, substr(local_date, 1, 7) AS month, category_id, account_id, type, sum(amount) AS amount, count(*) AS n
    FROM transactions WHERE deleted_at IS NULL AND type <> 'transfer' GROUP BY 1, 2, 3, 4, 5),
cache AS (
  SELECT user_id, month, category_id, account_id, type, amount, n FROM category_month_totals WHERE n <> 0 OR amount <> 0),
trecount AS (
  SELECT user_id, substr(local_date, 1, 7) AS month, account_id, to_account_id, sum(amount) AS amount, count(*) AS n
    FROM transactions WHERE deleted_at IS NULL AND type = 'transfer' GROUP BY 1, 2, 3, 4),
tcache AS (
  SELECT user_id, month, account_id, to_account_id, amount, n FROM transfer_month_totals WHERE n <> 0 OR amount <> 0)
SELECT
  (SELECT count(*) FROM (SELECT * FROM recount EXCEPT SELECT * FROM cache)) AS category_missing,
  (SELECT count(*) FROM (SELECT * FROM cache EXCEPT SELECT * FROM recount)) AS category_extra,
  (SELECT count(*) FROM (SELECT * FROM trecount EXCEPT SELECT * FROM tcache)) AS transfer_missing,
  (SELECT count(*) FROM (SELECT * FROM tcache EXCEPT SELECT * FROM trecount)) AS transfer_extra,
  (SELECT count(*) FROM triggers_present) AS triggers;   -- sketch: count of the 9 expected names in sqlite_master
```

It also re-checks `account_balances` against its recount, which covers the ADR 0033 check for free. Everything must read 0 except `triggers = 9`. It reads every transaction once, a few thousand rows on production today. Run it before every ship that touches `transactions` and after the 3a deploy (the "run on real D1 before ship" rule).

### 2.8 Migration safety

- Only CREATE TABLE, CREATE TRIGGER and INSERT. No ALTER on `transactions`, nothing that makes drizzle-kit rebuild it.
- Test on a production copy before shipping 3a:
  1. `pnpm --filter @trace/api wrangler d1 export trace-db --remote --output <scratch>/prod.sql`.
  2. Import it into a throwaway local D1 with its own `--persist-to` folder.
  3. Apply 0018 with `migrations apply --local --persist-to`.
  4. Run `rollup-check.sql` against it (expect 0) and time the backfill.
  5. Delete the export and the folder.
- Add a "Watch" line to ADR 0033 and ADR 0036: a migration that rebuilds `transactions` must recreate all nine triggers and re-run both backfills. Both D1 tests fail if it doesn't.

---

## 3. Trends API

`GET /api/insights/trends?months=6|12&period=YYYY-MM`. `months` defaults to 6. `period` is the selected period for the table and payees and defaults to the current one. The route goes in `insights.routes.ts`, with OpenAPI, a Bruno request at `bruno/insights/trends.bru`, and the schema in `packages/shared/src/trends-schemas.ts` (zod; the pure shaping goes in `trends.ts`, which has no zod).

### 3.1 Response (example, start day 25, split on)

```json
{
  "monthStartsOn": 25,
  "basis": "split",
  "periods": [
    { "key": "2026-07", "start": "2026-06-25", "end": "2026-07-24", "current": false,
      "income": 9500000, "refunds": 120000,
      "spent": { "needs": 4100000, "wants": 2300000, "unsorted": 180000 },
      "saved": 1900000, "savingsRate": 20 },
    { "key": "2026-12", "start": "2026-11-25", "end": "2026-12-24", "current": true, "daysLeft": 11,
      "income": 9500000, "refunds": 0,
      "spent": { "needs": 2600000, "wants": 1500000, "unsorted": 90000 },
      "saved": 500000, "savingsRate": null }
  ],
  "selected": "2026-12",
  "categories": [
    { "categoryId": "0193…", "bucket": "want", "spent": 820000, "average": 640000, "change": 180000,
      "history": [600000, 710000, 580000, 690000, 620000, 820000] }
  ],
  "payees": [ { "name": "Swiggy", "count": 14, "amount": 410000 } ],
  "firstDate": "2026-05-02",
  "calendarNote": null
}
```

Field rules:

- `periods` runs oldest to newest, with the current period last (partial, `current: true`, `savingsRate: null`).
- `spent` nets refunds out (3c). Before 3c, `refunds` is always 0.
- `saved` uses the engine rules: transfers into savings accounts minus transfers out to spending accounts (`savedBy`), plus savings-bucket expenses that are not shuffles (`isSavingsShuffle`).
- `savingsRate` is `round(saved × 100 / income)`, or null when income is 0.
- `basis: "split" | "plain"`: when the split is off, the clients draw spent and saved, without the bucket colours.
- `categories` covers spending categories rolled up to the top level (subcategories into their parent). `average` is the mean of the full periods before the selected one, at most `months − 1`, counting periods with no spend as 0, and only from the period of `firstDate` onwards. `change = spent − average`. `history` is per period, for the expandable row.
- `payees`: the top 5 by amount for the selected period, from raw transactions (payee is not in the rollup). Names are compared trimmed and lower-cased, and the first original spelling is shown. Expense rows only, minus refunds against the same payee.

### 3.2 Queries (one `db.batch`, query builder only)

1. Settings by primary key: time zone, `month_starts_on`, split.
2. Categories with their parent (bucket, kind) through `categories_user_order_idx`.
3. Accounts (`counts_as_savings`, `type`) through `accounts_user_order_idx`.
4. `category_month_totals` where `user_id = ? and month between ? and ?`: a primary-key prefix range. It covers `months + 1` calendar months when `s ≠ 1`.
5. `transfer_month_totals`, the same range.
6. Edge slices, only when `s ≠ 1`: raw `transactions` grouped by `(substr(local_date,1,7), category_id, account_id, to_account_id, type)` over the head or tail ranges. That is `months + 1` OR'd ranges (2 bound values each, at most 28, under the 100 limit), on `transactions_user_date_idx`.
7. Payees for the selected period (≤ 31 days, same index), `group by lower(trim(payee)) order by sum desc limit 5`.
8. First transaction date (ascending, limit 1).

Statement 6 is built only when `s ≠ 1`; otherwise it is `where 0`, the same trick `plan.reads.ts` uses.

### 3.3 CPU and rows estimate

| Case | Rows read | Worker CPU |
|---|---|---|
| 6 months, start day 1 | ~300 rollup + ~100 payees + ~40 categories and accounts | < 0.5 ms (summing about 400 rows into about 100 numbers) |
| 12 months, start day 25 | ~650 rollup + ~800 edge raw + ~150 payees | < 1 ms |
| 12 months, start day 16 (worst) | ~650 + ~1,700 edge raw | ~1 ms |

Reading 12 months raw today would cost 3,000 to 5,000 rows for an SMS-heavy person. The response is about 6 to 10 KB of JSON. The arithmetic goes in `@trace/shared/trends.ts` (`assembleTrends(input)`), pinned by `trends-golden.json`. The Dart client only formats the result, but the golden file still checks that it parses the shape.

---

## 4. Trends screen (web and Android)

### 4.1 Where it lives

ADR 0037 says Plan owns the month, and Trends is the history of months. Trends goes inside the Plan tab:

- web: `src/routes/_app/plan_.trends.tsx` (path `/plan/trends`, the same pattern as `plan_.budgets.tsx`), in `features/trends/`;
- Android: `/plan/trends` pushed inside the Plan `StatefulShellRoute` branch, in `lib/features/trends/`.

Entry points:

- Plan's month header gets a "Trends" row with a tiny 6-bar sparkline of spent;
- Home's spending card gets a "See trends" link.

No new tab, and no Settings entry. Both route tables (`routes.test.ts`, `route_table_test.dart`) get the new path.

### 4.2 Layout (phone first; wide web puts the table and payees side by side)

1. **Header:** "Trends", a 6 months / 12 months segmented control, and a muted line "Months start on the 25th" when `monthStartsOn ≠ 1`.
2. **Main chart:** one stacked bar per period, stacked from the bottom: needs, wants, not sorted, then saved on top. Colours come from the split card's bucket tokens; "not sorted" is neutral.
   - A short horizontal **income tick** sits over each bar.
   - The current period's bar is lighter, with "so far".
   - Tapping a bar selects that period, and the table and payees follow. The selected bar gets an outline.
   - When the split is off: spent (one colour) plus saved, with the income tick.
   - x labels are short month names (`Dec`). A period's full dates appear in the summary line.
3. **Summary line for the selected period:** "25 Nov – 24 Dec · Came in ₹95,000 · Spent ₹41,900 · Saved ₹5,000 (5%)".
4. **Category table:** category, this period, usual (average), change in words ("₹1,800 more than usual" or "₹600 less"; no red, per ADR 0036's tone). Sorted by this period's spend. Tapping a row expands its history bars (web) or opens a sheet (Android).
5. **Top payees:** 5 rows of name, number of payments and total. Tapping one opens Transactions filtered by that payee and period, if the filter exists; otherwise the row is not tappable.

### 4.3 States (states.md)

| State | What shows |
|---|---|
| Loading | Chart-shaped skeleton plus 5 row skeletons, after the usual delay |
| Empty (no transactions) | "Trends fill in after your first month." plus a New entry button |
| One period only | One bar plus "Next month you'll see how it compares." Table without an average column |
| Fewer full periods than asked | Show what exists; the average says "usual (3 months)" |
| Error | Inline error with Retry; a cached copy stays visible if present |
| Offline | Last cached response plus the offline banner (web TanStack cache, Android cache), "Showing saved figures" |
| Refunds larger than spend in a category | The row shows "−₹200 (refunds)"; the bar segment floors at 0 for drawing only |

Accessibility: the chart has a role="img" summary ("Spent rose from ₹38,000 in July to ₹41,900 in December") and an equivalent hidden table. Bars are keyboard selectable (arrow keys, web). Android checks 200% text and TalkBack per bar. There are no colour-only meanings, because the legend is labelled.

### 4.4 Web chart: hand-drawn SVG

| Option | Gzip cost | Stacked bars | Fit |
|---|---|---|---|
| Recharts | ~100 KB+ | Yes | Removed in wave 2.2; too heavy for one chart |
| Chart.js (tree-shaken) | ~40 to 60 KB | Yes | Canvas: worse accessibility, token colours through JS |
| uPlot | ~20 KB | Needs a plugin | Built for time series, not stacked categories |
| visx (shape and scale) | ~15 to 25 KB | Yes | Brings d3 modules; more than 12 rects need |
| **Hand SVG component** | **~2 KB** | **12 × 4 rects plus ticks** | **Tokens through `currentColor` and classes, fluid `viewBox`, full a11y** |

Recommendation: `features/trends/components/trend-bars.tsx`, about 120 lines. The SVG uses a `viewBox` and `preserveAspectRatio="none"` for the bars, with labels as HTML outside the SVG so text stays rem-based. CSS variables never go in SVG attributes (design.md gotcha); colours go through `className` and `fill-[…]` token utilities. It sits in the Trends route chunk (`autoCodeSplitting`), so the entry chunk is unchanged; check `pnpm --filter @trace/web build` and the ZodError grep. The zod schema is imported only by the API, and the web uses types only.

### 4.5 Android

`trends_chart.dart` is a `CustomPainter` modelled on the Overview day bars, with no chart package. It draws stacked rects and the income tick and handles taps through `GestureDetector` hit tests on the bar rects. A `Semantics` node per bar carries its label.

Files: `trends_screen.dart`, `trends_chart.dart`, `category_table.dart`, `payees_list.dart`, and `lib/core/api/trends_api.dart` (hand-mirrored client plus test). Goldens for the chart (light, dark, 200% text) and for the empty and one-period states. Keep each file under 500 lines.

---

## 5. Month start day

### 5.1 Setting and rule

- `ALTER TABLE user_settings ADD month_starts_on integer NOT NULL DEFAULT 1` in migration `0019`. Zod accepts 1 to 31 on `PATCH /api/settings` (`monthStartsOn`).
- **Clamp:** in a month shorter than `s`, the period starts on that month's last day. With s = 31, periods start on 31 Jan, 28 Feb (29 in a leap year), 31 Mar, 30 Apr, and so on.
- **Period** with label L runs from `startOf(L)` to `startOf(next(L)) − 1 day`.
- **Label rule (fixed, so no month is skipped or doubled):** for s = 1 to 15 the period takes the month it starts in; for s = 16 to 31 it takes the next month. So s = 25 makes "January" run 25 Dec to 24 Jan. This matches "the calendar month holding most days" for every s except 15 and 16, which are near ties in some months. A rule based on each month's length would give two "March" periods for s = 16 (16 Feb is labelled March, and so is 16 Mar), which is the Wallet-style bug.
- **One shared module**, `packages/shared/src/periods.ts`, holds `clampStart`, `periodOf(date, s) → key`, `periodRange(key, s) → {start, end}`, `currentPeriodIn(tz, now, s)`, `previousPeriod`, `daysInPeriod`, `periodLabel`. Its Dart mirror is `apps/mobile/lib/core/periods.dart`, and `periods-golden.json` (every s from 1 to 31 × 26 months including two Februaries) is read by both test suites. `currentMonthIn` stays for calendar uses.
- **Changing the day** recomputes everything and deletes nothing. Budgets keep their `YYYY-MM` key and only the dates it covers move. The rollup needs nothing.

### 5.2 Everything that changes in one release (3b)

| Place | Today | Change |
|---|---|---|
| `budgets.service.ts` `spentByCategory` | `${month}-01`..`-31` | `periodRange(month, s)` |
| `budgets.service.ts` `carryForward` and `isCurrentMonthSomewhere` (ADR 0035) | current calendar month | `currentPeriodIn(tz, now, s)`; the cheap check becomes "label is the current period somewhere between UTC−12 and UTC+14" |
| `listBudgets` and the budgets route | month key | unchanged key; also return `{ start, end }` so clients can show dates |
| `plan.reads.ts` (`rows`, `income`, `previousSpent`) | calendar ranges | the period range; the 3-month average uses the rollup assembly from 3a |
| `money-plan.ts` `workOutPlan` | `start = month-01`, `daysInMonth` | takes `period: {start, end}` in its input; days left and the partial first period follow it; golden cases added for s = 25 |
| `plan.service.ts` `loadPlan` | `currentMonthIn` | `currentPeriodIn` |
| `overview.ts` `overviewStart` and `summarize` (month spent, same point last month) | `startOfMonth`, `sameDayLastMonth` | period start, and the same day offset in the previous period |
| `overview.service.ts` | `today.slice(0,7)` | `periodOf(today, s)` |
| `insights.service.ts` weekly recap | `to.slice(0,7)` | `periodOf(to, s)` for budgets and the split line; the week stays a week |
| `month-end.ts` (month-end card) | day ≤ 7 of a calendar month | first 7 days of the period, asking about the previous period |
| Trends | calendar in 3a | periods via `monthStartsOn` (3a's assembly already handles s ≠ 1) |
| Web | `today.slice(0, 7)` in plan-page, overview-page, plan-setup-dialog, transaction-view; `startOfMonth` in transactions-page's "This month" filter | use the server's period from `/api/plan` or `/api/overview` (`period.start`, `period.end`, `key`); the transactions filter uses `periodRange` from settings |
| Android | the same spots in Plan, Budgets, Home, the weekly recap and the transactions filter (`lib/core/dates.dart` month helpers) | same, through `periods.dart` |
| Android widgets | "Spent this month" caption; figure from the app's snapshot | the figure comes from the server's period total; the caption stays "this month" (it means the person's month) |
| Settings UI | none | Settings → Plan: "Month starts on" day picker (1 to 31), help "Pick your pay day. Day 31 means the last day of shorter months." |
| Copy | "December" | the label stays; Plan and Budgets show "25 Nov – 24 Dec" under the month name when s ≠ 1 |

### 5.3 Early pay

ADR 0036 lists an optional rule: a salary landing up to 5 days early counts toward the next period. **Recommendation: leave it out of wave 3.** It makes one row count in a different period from its date, which breaks "periods sum to the rollup" and the Trends recount. The person can set the start day a few days before pay day instead; the help text says so ("Salary sometimes early? Pick a day or two before."). Weekend-payday drift stays visible in "Came in" (2 salaries or none), and a set take-home figure is unaffected.

### 5.4 Tests

- `periods.test.ts` plus the golden file:
  - every s × month;
  - labels strictly increasing with no gaps;
  - each day belongs to exactly one period;
  - s = 29, 30, 31 in February of leap and normal years;
  - the year boundary (a December period labelled January of the next year).
- `budgets-carry.d1.test.ts`: s = 25. On 26 Dec the current label is "2027-01", and it is filled from "2026-12" once. A start-day change mid-period doesn't double-fill.
- `plan.d1.test.ts`: s = 25, a salary on the 25th counts in the new period, and days left are correct.
- Overview tests: month-to-date and the previous period's same point.
- Dart: `periods_test.dart` reads the golden file. Android goldens for Plan with a date range.

---

## 6. Refunds, cash check, carry-over, income basis

### 6.1 Refunds (negative spend)

- **Model:** a transaction with `type = 'income'` and a **spending** category is a refund. The DB check already allows it (it only requires a category). Only the API's "kind must match type" rule changes: income may take an expense category. No migration, and the rollup needs nothing, because category kind is joined at read time.
- **Every figure nets it:**
  - category spent = expense − refunds (budgets, plan buckets, Trends, Home by category, weekly recap);
  - income, the average and "last month's income" count income-kind categories only;
  - Home's daily bars show the net per day, floored at 0 for drawing.
- **Engine:** `PlanRow` gets `categoryKind`. In `workOutPlan`, an income row whose kind is expense does `spent[bucket] -= amount`. A refund of a savings-bucket purchase lowers `spent.savings`. A category or bucket can go negative within a period (a refund of last month's purchase); totals stay honest, and the UI shows "−₹200 (refunds)".
- **Matching:** there is no link column. The transaction detail's ••• menu gets **"Record a refund"**, which opens New entry as income with the original's category, account and payee prefilled and the amount editable (YNAB and Copilot both match by category, by hand). Captured refunds (SMS "refund", "reversal") land in Review as income. Review suggests the spending category of the latest expense with the same payee in the last 60 days, through `transactions_user_date_idx` with a limit.
- **UI:** New entry's income side gets a "Refund" chip that switches the category picker to spending categories. Rows show "Refund" in the type line. Copy: "Refund · counts against Shopping".
- **API:** `POST` and `PATCH /api/transactions` accept income with an expense category. The OpenAPI docs and Bruno get a `create-refund.bru`. `toTransaction` adds `isRefund: boolean`, derived from the joined category kind, so the clients don't need a second lookup.

### 6.2 Cash check

The question: "Is there enough in the bank for what's due before pay day?"

- **Cash** = the sum of balances (opening balance plus `account_balances.delta`) of live, unarchived accounts of type bank, cash or wallet, plus savings-type accounts that don't count as savings.
- **Pay day** = the next period start (`periodRange(next, s).start`). With s = 1 that is the 1st of next month, and the label says "before the 1st".
- **Card dues** are worked out per credit line, or per card when it bills alone:
  - last bill date `B` = the latest bill day on or before today (clamped);
  - statement owed `S = max(0, −(balance − changes since B))`, where "changes since B" sums the card's rows with `local_date > B`: spends negative, transfers in (payments) positive;
  - paid since `P` = transfers into the card with `local_date > B`;
  - **due = max(0, S − P)** if its due date is before pay day, otherwise 0.
  - A card with no bill day shows "Add a bill day to include this card" and is left out.
- **Bills due** = expense series occurrences from today to pay day − 1 (the engine's `bills.items` filtered by date). Transfers to cards are left out because the card dues cover them.
- **Short** = max(0, card dues + bills − cash).
- **API:** `GET /api/plan` gets `cashCheck: { cash, payDay, cardDues: [{ creditLineId, name, statementOwed, paid, due, dueDate }], bills, totalDue, short } | null`. It is null for a past or future period, and when the person has no spending accounts. Extra reads in the same batch: card rows since the earliest `B` (`transactions_user_account_idx`, at most about 31 days per card) and transfers into cards (`transactions_user_to_account_idx`, a handful a year). About 2 more statements, and rows read stay in the tens.
- **Copy** (no alarm colour):
  - enough: "Your bank accounts hold ₹52,000. ₹38,900 is due before 25 Dec."
  - short: "Your bank accounts hold ₹31,000; ₹38,900 is due before 25 Dec. Short by ₹7,900." Links go to the card and the bills.
  - The card sits under the Plan breakdown and shows on Home only when short.
- **Edge cases:**
  - card balance in credit: due 0;
  - a payment larger than the statement: due 0;
  - shared line with `bill_together`: one due per line;
  - archived cards are included (the money is still owed);
  - the bill day falls on a day the month lacks: clamped;
  - cash in a non-INR account is impossible (base currency is fixed);
  - negative cash (an overdrawn account) counts as negative.

### 6.3 Leftover carry-over

- **Rule:** in the first 7 days of a period, when the previous period ended with Left to spend > 0, the month-end card offers three choices: **Record a transfer** (exists), **Add to January's plan**, or **Not now**. Carry-over is positive only; overspending never carries (YNAB-style calm, ADR 0036 tone).
- **Frozen amount:** past periods recompute with today's settings, so the carried amount is stored when tapped. It does not move if last period's transactions change later; the breakdown says "Carried from December (as of 3 Jan)".
- **Storage:** migration `0020` adds `plan_carry (user_id, month, amount, created_at, PRIMARY KEY (user_id, month)) WITHOUT ROWID`, with `user_id` cascade.
- **Formula:** Left to spend = plan income **+ carried** − set aside − spent − bills − kept. Per day follows. The split targets don't change: carry-over is spending money, not income.
- **Edge cases:**
  - one carry per period; tapping again replaces it, and "Remove" deletes it;
  - "Record a transfer" and "Add to plan" exclude each other on the card;
  - basis "budgets" (no income): not offered;
  - a first partial period: offered normally.
- **API:**
  - `PUT /api/plan/carry` `{ month, amount }`: the server recomputes last period's leftover and refuses an amount above it (400 `VALIDATION_ERROR`);
  - `DELETE /api/plan/carry?month=`;
  - `GET /api/plan` returns `carried: { amount, from, at } | null` and `income.carried`.
  - Bruno for each.
- Per-budget rollover (the existing `budgets.rollover`) is unchanged and separate.

### 6.4 "Last month's income" basis

- `ALTER TABLE user_settings ADD income_basis text` (null = auto) in migration 0020. Values: `set`, `average`, `last`.
- `last` uses the previous full period's income from the rollup assembly. It suits irregular earners. The setup sheet offers "Use last month (₹X)" next to "Use the average".
- The engine's `PlanBasis` gains `"last"`, labelled "Based on last month's income". It goes into the confidence reasons as `average` does.
- **Saved before pay day** (EPF, VPF, NPS) from ADR 0036 v2 is a small `user_settings.saved_before_pay` that adds to `saved`. Recommended to defer to wave 4 (decision 6) to keep 3c small.

---

## 7. Phasing

Each release ships on web and Android together. Work goes in this order:

1. **Contract first.** The lead commits the shared types and schemas and the golden JSON stubs.
2. **Three Sonnet agents in parallel, one per folder.** Server: `apps/api`, `packages/shared`, `packages/db`, `bruno`. Web: `apps/web`. Android: `apps/mobile`.
3. **Lead review and docs.** The lead reviews and updates the docs: ADR 0036 amendment, `database.md`, `features.md`, `progress.md`.

### 3a: rollup and Trends (release v0.23.0)

| Track | Tasks |
|---|---|
| Contract (lead) | `trends-schemas.ts`, `trends.ts` signature, `trends-golden.json` cases, route path, nav entries |
| Server | Migration 0018 (tables, 6 triggers, backfill) and Drizzle schema; `month-totals.d1.test.ts` (500 ops); `trends.d1.test.ts` (assembly for every start day, meter); `assembleTrends` plus golden; `GET /api/insights/trends`; switch the plan's 3-month average to the rollup; `rollup-check.sql` and the script; Bruno `insights/trends.bru` |
| Web | `/plan/trends` route; `features/trends/` (page, `trend-bars.tsx` SVG, category table, payees, states); Plan "Trends" row and Home link; route tests; bundle check |
| Android | `lib/features/trends/` (screen, CustomPainter chart, table, payees); `trends_api.dart` plus test; route `/plan/trends` and Plan row; goldens; route table test |
| Verify | `pnpm check`, `flutter analyze && flutter test`; migration on a deleted-after-use production copy plus `rollup:check` = 0; after deploy, `rollup:check --remote` and Sentry |

### 3b: month start day (release v0.24.0)

| Track | Tasks |
|---|---|
| Contract (lead) | `periods.ts` API, `periods-golden.json`, `PlanInput.period`, period fields on `/api/plan`, `/api/overview`, `/api/budgets` |
| Server | Migration 0019 (`month_starts_on`); `periods.ts` plus tests; every row in 5.2 for the server and shared; settings PATCH; carry-forward; engine goldens for s = 25; D1 tests listed in 5.4; Bruno settings update |
| Web | Settings → Plan day picker; replace every `slice(0, 7)` and `startOfMonth` use listed in 5.2; period dates under month names; tests |
| Android | `periods.dart` plus golden test; same replacements; Settings picker; widget figure source; goldens |
| Verify | All suites; on a production copy, set s = 25 for the owner's user and compare Plan, Budgets, Home and the weekly recap by hand; on the 1st after deploy, check that the budgets came across once |

### 3c: refunds, cash check, carry-over, income basis (release v0.25.0)

| Track | Tasks |
|---|---|
| Contract (lead) | `PlanRow.categoryKind`, `cashCheck`, `carried`, `PlanBasis "last"`, `isRefund` |
| Server | Migration 0020 (`plan_carry`, `income_basis`); refund validation and netting in budgets, plan, overview, weekly and Trends; engine goldens (refunds, carry, last basis); cash check reads and maths with tests (shared line, in credit, paid since the bill, no bill day); carry endpoints; Review refund suggestion; Bruno |
| Web | Refund chip and "Record a refund"; cash check card; month-end card's third choice; setup "Use last month"; tests |
| Android | Same features; goldens |
| Verify | All suites; production copy run; `rollup:check` |

Sizes: 3a is about L (the server holds most of the risk), 3b is M to L (wide but shallow, many call sites), and 3c is M.

---

## 8. Open decisions for the owner

1. **Rollup by calendar month, with custom periods assembled at read time** (recommended), or a period-keyed rollup rebuilt on every start-day change. Recommendation: calendar months. They need no rebuild, keep the triggers as simple as ADR 0033's, and keep the period rule in one place (TS plus Dart).
2. **Trends follows the month start day** (recommended), or always shows calendar months. Recommendation: follow it, so "December" means the same thing on Plan and Trends. The assembly costs a few hundred extra rows.
3. **Label rule:** start days 1 to 15 take the start month, 16 to 31 the next month (recommended), instead of a strict "most days" rule that varies with month length and can double a label.
4. **No early-pay rule in wave 3** (recommended). The person picks a start day a little before pay day.
5. **Refunds as income in a spending category, with no link column**, plus a "Record a refund" prefill (recommended), instead of a new `refund_of` column now. A link can be added later with an `ALTER ADD`.
6. **Carry-over positive only, frozen when tapped**, exclusive with "Record a transfer" on the month-end card (recommended). "Saved before pay day" moves to wave 4.
7. **Web chart drawn by hand in SVG** (recommended, about 2 KB, in the route chunk), instead of adding a chart library.
