-- Account balance rollup (ADR 0033). account_balances caches what each account's live
-- transactions add to its opening balance. Triggers keep it in the same statement as
-- every insert, edit, soft delete, restore and hard delete of a transaction, whoever
-- writes it (the API, the cron, capture sync, review), so it cannot drift.
-- Removals only UPDATE (never insert), so a user-delete cascade never re-creates a row.
-- Triggers first, then the backfill (INSERT OR REPLACE), so no write can fall between.
-- A future migration that rebuilds `transactions` drops these triggers: recreate them
-- (account-balances.d1.test.ts fails if they are missing).
CREATE TRIGGER `transactions_balance_insert` AFTER INSERT ON `transactions` WHEN new.deleted_at IS NULL
BEGIN
  INSERT INTO account_balances (account_id, user_id, delta, n)
    SELECT new.account_id, new.user_id, CASE new.type WHEN 'income' THEN new.amount ELSE -new.amount END, 1 WHERE true
    ON CONFLICT(account_id) DO UPDATE SET delta = delta + excluded.delta, n = n + 1;
  INSERT INTO account_balances (account_id, user_id, delta, n)
    SELECT new.to_account_id, new.user_id, new.amount, 1 WHERE new.type = 'transfer' AND new.to_account_id IS NOT NULL
    ON CONFLICT(account_id) DO UPDATE SET delta = delta + excluded.delta, n = n + 1;
END;
--> statement-breakpoint
CREATE TRIGGER `transactions_balance_update` AFTER UPDATE OF type, amount, account_id, to_account_id, deleted_at ON `transactions`
BEGIN
  UPDATE account_balances SET delta = delta - (CASE old.type WHEN 'income' THEN old.amount ELSE -old.amount END), n = n - 1
    WHERE account_id = old.account_id AND old.deleted_at IS NULL;
  UPDATE account_balances SET delta = delta - old.amount, n = n - 1
    WHERE account_id = old.to_account_id AND old.type = 'transfer' AND old.deleted_at IS NULL;
  INSERT INTO account_balances (account_id, user_id, delta, n)
    SELECT new.account_id, new.user_id, CASE new.type WHEN 'income' THEN new.amount ELSE -new.amount END, 1 WHERE new.deleted_at IS NULL
    ON CONFLICT(account_id) DO UPDATE SET delta = delta + excluded.delta, n = n + 1;
  INSERT INTO account_balances (account_id, user_id, delta, n)
    SELECT new.to_account_id, new.user_id, new.amount, 1 WHERE new.deleted_at IS NULL AND new.type = 'transfer' AND new.to_account_id IS NOT NULL
    ON CONFLICT(account_id) DO UPDATE SET delta = delta + excluded.delta, n = n + 1;
END;
--> statement-breakpoint
CREATE TRIGGER `transactions_balance_delete` AFTER DELETE ON `transactions` WHEN old.deleted_at IS NULL
BEGIN
  UPDATE account_balances SET delta = delta - (CASE old.type WHEN 'income' THEN old.amount ELSE -old.amount END), n = n - 1
    WHERE account_id = old.account_id;
  UPDATE account_balances SET delta = delta - old.amount, n = n - 1
    WHERE account_id = old.to_account_id AND old.type = 'transfer';
END;
--> statement-breakpoint
INSERT OR REPLACE INTO account_balances (account_id, user_id, delta, n)
SELECT a.id, a.user_id,
       coalesce((SELECT sum(CASE t.type WHEN 'income' THEN t.amount ELSE -t.amount END) FROM transactions t
                  WHERE t.user_id = a.user_id AND t.account_id = a.id AND t.deleted_at IS NULL), 0)
     + coalesce((SELECT sum(t.amount) FROM transactions t
                  WHERE t.user_id = a.user_id AND t.to_account_id = a.id AND t.type = 'transfer' AND t.deleted_at IS NULL), 0),
       (SELECT count(*) FROM transactions t WHERE t.user_id = a.user_id AND t.account_id = a.id AND t.deleted_at IS NULL)
     + (SELECT count(*) FROM transactions t WHERE t.user_id = a.user_id AND t.to_account_id = a.id AND t.type = 'transfer' AND t.deleted_at IS NULL)
  FROM accounts a;
