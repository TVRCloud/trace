-- Read-only check of the rollups on the real D1 (ADR 0033, ADR 0036 v2). SELECT only: it changes nothing.
-- Run: pnpm --filter @trace/api rollup:check
-- Every column must read 0, except `triggers`, which must read 9 (three balance triggers, six month-totals triggers).
-- It reads every transaction once (a few thousand rows). Run it before every ship that touches `transactions` and after
-- a deploy that applies a migration.
WITH recount AS (
  SELECT user_id, substr(local_date, 1, 7) AS month, category_id, account_id, type, sum(amount) AS amount, count(*) AS n
    FROM transactions WHERE deleted_at IS NULL AND type <> 'transfer' GROUP BY 1, 2, 3, 4, 5),
cache AS (
  SELECT user_id, month, category_id, account_id, type, amount, n FROM category_month_totals WHERE n <> 0 OR amount <> 0),
trecount AS (
  SELECT user_id, substr(local_date, 1, 7) AS month, account_id, to_account_id, sum(amount) AS amount, count(*) AS n
    FROM transactions WHERE deleted_at IS NULL AND type = 'transfer' GROUP BY 1, 2, 3, 4),
tcache AS (
  SELECT user_id, month, account_id, to_account_id, amount, n FROM transfer_month_totals WHERE n <> 0 OR amount <> 0),
brecount AS (
  SELECT id AS account_id,
         coalesce((SELECT sum(CASE t.type WHEN 'income' THEN t.amount ELSE -t.amount END) FROM transactions t
                    WHERE t.user_id = a.user_id AND t.account_id = a.id AND t.deleted_at IS NULL), 0)
       + coalesce((SELECT sum(t.amount) FROM transactions t
                    WHERE t.user_id = a.user_id AND t.to_account_id = a.id AND t.type = 'transfer' AND t.deleted_at IS NULL), 0) AS delta,
         (SELECT count(*) FROM transactions t WHERE t.user_id = a.user_id AND t.account_id = a.id AND t.deleted_at IS NULL)
       + (SELECT count(*) FROM transactions t WHERE t.user_id = a.user_id AND t.to_account_id = a.id AND t.type = 'transfer' AND t.deleted_at IS NULL) AS n
    FROM accounts a),
bcache AS (
  SELECT account_id, delta, n FROM account_balances WHERE n <> 0 OR delta <> 0),
brecount_nonzero AS (
  SELECT account_id, delta, n FROM brecount WHERE n <> 0 OR delta <> 0)
SELECT
  (SELECT count(*) FROM (SELECT * FROM recount EXCEPT SELECT * FROM cache)) AS category_missing,
  (SELECT count(*) FROM (SELECT * FROM cache EXCEPT SELECT * FROM recount)) AS category_extra,
  (SELECT count(*) FROM (SELECT * FROM trecount EXCEPT SELECT * FROM tcache)) AS transfer_missing,
  (SELECT count(*) FROM (SELECT * FROM tcache EXCEPT SELECT * FROM trecount)) AS transfer_extra,
  (SELECT count(*) FROM (SELECT * FROM brecount_nonzero EXCEPT SELECT * FROM bcache)) AS balance_missing,
  (SELECT count(*) FROM (SELECT * FROM bcache EXCEPT SELECT * FROM brecount_nonzero)) AS balance_extra,
  (SELECT count(*) FROM category_month_totals WHERE n < 0) + (SELECT count(*) FROM transfer_month_totals WHERE n < 0) AS negative_counts,
  (SELECT count(*) FROM sqlite_master WHERE type = 'trigger' AND tbl_name = 'transactions' AND name IN (
     'transactions_balance_insert', 'transactions_balance_update', 'transactions_balance_delete',
     'transactions_cmt_insert', 'transactions_cmt_update', 'transactions_cmt_delete',
     'transactions_tmt_insert', 'transactions_tmt_update', 'transactions_tmt_delete')) AS triggers;
