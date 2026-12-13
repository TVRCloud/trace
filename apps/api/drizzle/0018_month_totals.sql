-- Monthly totals rollup (ADR 0036 v2). category_month_totals and transfer_month_totals cache each user's live
-- transactions by calendar month (substr(local_date, 1, 7)); a custom month start day is put together at read time,
-- so changing it rebuilds nothing. Six triggers keep them in the same statement as every insert, edit, soft delete,
-- restore and hard delete of a transaction, whoever writes it. Removals only UPDATE (never insert), so a user-delete
-- cascade never re-creates a row. A WHEN clause skips edits that change nothing relevant (a payee or note edit).
-- Triggers first, then the backfill (INSERT OR REPLACE), so no write can fall between.
-- CREATE only: `transactions` is never rebuilt. A future migration that rebuilds it drops these triggers (and the
-- balance ones): recreate all nine and re-run the backfills (month-totals.d1.test.ts and account-balances.d1.test.ts fail if missing).
CREATE TABLE `category_month_totals` (
	`user_id` text NOT NULL,
	`month` text NOT NULL,
	`category_id` text NOT NULL,
	`account_id` text NOT NULL,
	`type` text NOT NULL,
	`amount` integer DEFAULT 0 NOT NULL,
	`n` integer DEFAULT 0 NOT NULL,
	PRIMARY KEY(`user_id`, `month`, `category_id`, `account_id`, `type`),
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
) WITHOUT ROWID;
--> statement-breakpoint
CREATE TABLE `transfer_month_totals` (
	`user_id` text NOT NULL,
	`month` text NOT NULL,
	`account_id` text NOT NULL,
	`to_account_id` text NOT NULL,
	`amount` integer DEFAULT 0 NOT NULL,
	`n` integer DEFAULT 0 NOT NULL,
	PRIMARY KEY(`user_id`, `month`, `account_id`, `to_account_id`),
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
) WITHOUT ROWID;

--> statement-breakpoint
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
--> statement-breakpoint
INSERT OR REPLACE INTO category_month_totals (user_id, month, category_id, account_id, type, amount, n)
SELECT user_id, substr(local_date, 1, 7), category_id, account_id, type, sum(amount), count(*)
  FROM transactions WHERE deleted_at IS NULL AND type <> 'transfer'
 GROUP BY user_id, substr(local_date, 1, 7), category_id, account_id, type;
--> statement-breakpoint
INSERT OR REPLACE INTO transfer_month_totals (user_id, month, account_id, to_account_id, amount, n)
SELECT user_id, substr(local_date, 1, 7), account_id, to_account_id, sum(amount), count(*)
  FROM transactions WHERE deleted_at IS NULL AND type = 'transfer'
 GROUP BY user_id, substr(local_date, 1, 7), account_id, to_account_id;
