# 0036. One money plan: left to spend, the needs / wants / savings split, and trends

- Status: Accepted (2026-12-11, v1 picks: Left to spend on once income or budgets exist, split opt-in; needs budgets held back; daily limit card merged into Left to spend, a manual limit wins; month start day and Trends in v2)
- Date: 2026-12-11
- Amended 2026-12-13 (ADR 0037, wave 2.7): one budgets list (Plan's budgets grouped by bucket and the Budgets screen are the same list; `/plan/budgets` stays the editing place and other doors redirect to it); credit cards live inside Accounts (`/accounts/cards`, old `/plan/credit-cards` paths redirect); the daily limit card is fully merged into Left to spend.

## Context

People ask one question more than any other: how much can I still spend this month? Trace has the parts of the answer spread over modules: transactions and captured payments (spent), recurring series (bills still to come), budgets (ADR 0035), credit lines and card dues (ADR 0028), accounts and their balances (ADR 0033), and the Review inbox (what isn't counted yet). No screen combines them. The owner also wants a 50/30/20-style split (needs, wants, savings) that a normal person can turn on in one tap, without losing category budgets, and an analytics module (issue #49).

Other apps either give one simple figure (Simplifi's spending plan, PocketGuard's Leftover, Monarch's flex number) or detailed category budgets, and several make people pick a mode (Monarch flex or category, Actual tracking or envelope). None in India offers an income-based figure or a needs/wants view. Research, journeys, wireframes, edge cases and sources: [docs/research/50-30-20-budget.md](../research/50-30-20-budget.md).

Constraints: Workers Free (10 ms CPU, 50 queries a request), D1 Free (5 million rows read a day), one request per screen (performance.md), web and Android in step.

## Decision

- **One engine.** A server module `plan` works out a month's money plan in one function, shared by `GET /api/plan` (the Plan screen, with that month's budgets), `GET /api/overview` (`plan` summary) and the weekly review. The arithmetic is a pure function in `@trace/shared/money-plan`, pinned by golden cases.
- **Left to spend** = plan income − savings set aside − spent (needs, wants, not sorted) − bills still due − what is left of needs budgets (after their own bills). Per day = (left to spend + spent today) / days left including today, fixed for the day. Card dues are never subtracted: card spends count when swiped and bill payments are transfers. The figure says when it is rough (payments waiting in Review, income averaged or missing, money not sorted, a first partial month) and explains itself line by line on tap. Over plan reads "₹X more than planned", never red, never blame.
- **Plan income** is a take-home figure the person sets (`user_settings.monthly_income`), else the average of the last 3 full months' income (labelled), else Left to spend falls back to budgets, else an invitation. Income received is shown, never substituted.
- **Buckets on categories.** `categories.bucket` (`need | want | savings | null`), null meaning "not sorted"; a subcategory inherits its parent's. Defaults backfilled by name; Other stays not sorted. New default categories Investments (savings) and EMI (need), offered to existing users in setup.
- **The split is opt-in, Left to spend is not.** Three whole percents (`split_needs`, `split_wants`, `split_savings`, all null = off), presets 50/30/20, 60/20/20, 70/20/10 and custom. Left to spend appears whenever plan income or budgets exist.
- **Budgets sit inside buckets.** A bucket shows target, spent (every category in it), in budgets, and not in a budget. Budgets above a bucket target get a soft line; nothing is blocked or changed. Needs budgets are held back from Left to spend; wants budgets are ceilings and are not.
- **Savings are counted from actions:** transfers into accounts that count as savings (net of money taken out to spending accounts) plus savings-bucket expenses. `accounts.counts_as_savings`, defaulting on for investment accounts and for savings accounts that receive no income, because an Indian salary account is a "savings account".
- **Periods:** calendar month in v1. A month start day (`month_starts_on`, 1-31, clamped) comes in v2 and applies app-wide (budgets, Overview, plan, weekly review), labelled by the calendar month holding most of the period's days; changing it recomputes and never deletes.
- **Trends (v2)** is one screen with one main chart: monthly stacked bars of needs, wants, saved and not sorted with an income tick, 6 or 12 months. Everything else there is a table. Forecast lines live on Plan, per-account months on the account page, net worth stays on Accounts. No pies, Sankey or heatmaps.
- **Rollup (v2, with Trends):** `category_month_totals (user_id, month, category_id, account_id, type, amount, n)` and `transfer_month_totals (user_id, month, account_id, to_account_id, amount, n)`, kept by triggers on `transactions` the way ADR 0033 keeps `account_balances` (insert, update of type, amount, account, to account, category, local date or deleted_at, delete; removals only update; triggers then an `INSERT OR REPLACE` backfill). Buckets and savings flags are joined at read time, so re-sorting never rebuilds it. v1 reads at most one month of transactions and does not need it.
- **Writes:** `PATCH /api/settings` (`monthlyIncome`, `split`), `PATCH /api/categories/{id}` (`bucket`), `PUT /api/categories/buckets` (the setup list in one batch), `PATCH /api/accounts/{id}` (`countsAsSavings`). Bruno requests for each.
- **Phasing:** v1 the engine, buckets, split, setup sheet, Overview card (merged with the daily limit card when a plan exists), Plan hero and breakdown, split card with budgets grouped by bucket, weekly-review line. v2 rollup, Trends, month start day, cash check with card dues, refunds as negative spend, "last month's income" basis, saved before pay day. v3 forecasts, recurring detection, sinking funds and goals in the savings line, per-transaction buckets through split transactions. Every phase ships on web and Android together.

## Consequences

- Every screen shows the same figure, because one function makes it; Overview gets a daily answer instead of only a record of spending.
- A past month is worked out with today's plan settings (take-home pay, split, buckets, which accounts count as savings): they are not stored per month, so changing them changes past months' figures too.
- The plan is only as good as its inputs; the confidence line and the breakdown make that visible instead of hiding it.
- One migration in v1 (`ALTER TABLE ADD` only, so the balance triggers survive); `docs/database.md`, `docs/features.md` and `docs/progress.md` change with it.
- `GET /api/plan` is 11 statements in one batch plus the ADR 0035 fill; Overview adds no round trip (it takes the month's budgets from the plan's batch). The contract as built, and its additions to the research JSON, are in the research doc (3.5, "As built").
- v2 adds six triggers on `transactions` and rows written per transaction write. A migration that rebuilds `transactions` drops them; `month-totals.d1.test.ts` (a seeded sequence of edits compared with a full recount) fails if they are missing or drift, and `rollup:check` compares them on the real D1 before a ship.
- A month start day changes what every "month" means; it must land in one release across budgets, Overview, plan and weekly review.
- Open for the owner: Left to spend on by default; hold back needs budgets only, or all budgets; merge the daily limit card; month start day in v2; Trends as its own screen.
