-- The money plan (ADR 0036). ALTER TABLE ADD only: `transactions` is never rebuilt, so the balance triggers (ADR 0033) stay.
ALTER TABLE `accounts` ADD `counts_as_savings` integer DEFAULT false NOT NULL;--> statement-breakpoint
ALTER TABLE `categories` ADD `bucket` text;--> statement-breakpoint
ALTER TABLE `user_settings` ADD `monthly_income` integer;--> statement-breakpoint
ALTER TABLE `user_settings` ADD `split_needs` integer;--> statement-breakpoint
ALTER TABLE `user_settings` ADD `split_wants` integer;--> statement-breakpoint
ALTER TABLE `user_settings` ADD `split_savings` integer;--> statement-breakpoint
-- Buckets for the default spending categories, by name (top level only; subcategories use their parent's).
-- Other stays not sorted. updated_at is left alone so no open form reads this as a change made on another device.
UPDATE `categories` SET `bucket` = CASE lower(trim(`name`))
    WHEN 'groceries' THEN 'need'
    WHEN 'transport' THEN 'need'
    WHEN 'fuel' THEN 'need'
    WHEN 'bills' THEN 'need'
    WHEN 'utilities' THEN 'need'
    WHEN 'rent' THEN 'need'
    WHEN 'health' THEN 'need'
    WHEN 'education' THEN 'need'
    WHEN 'emi' THEN 'need'
    WHEN 'food' THEN 'want'
    WHEN 'shopping' THEN 'want'
    WHEN 'travel' THEN 'want'
    WHEN 'entertainment' THEN 'want'
    WHEN 'subscriptions' THEN 'want'
    WHEN 'investments' THEN 'savings'
  END
WHERE `kind` = 'expense' AND `parent_id` IS NULL AND `bucket` IS NULL;--> statement-breakpoint
-- Counts as savings: investment accounts, and savings accounts that received no income in the last 90 days (an
-- Indian salary account is usually a "savings account", and moving money into it is not saving).
UPDATE `accounts` SET `counts_as_savings` = 1
WHERE `type` = 'investment'
   OR (`type` = 'savings' AND NOT EXISTS (
        SELECT 1 FROM `transactions` t
         WHERE t.`user_id` = `accounts`.`user_id` AND t.`account_id` = `accounts`.`id` AND t.`type` = 'income'
           AND t.`deleted_at` IS NULL AND t.`local_date` >= date('now', '-90 days')));
