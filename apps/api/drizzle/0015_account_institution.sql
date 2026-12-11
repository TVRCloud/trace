-- The bank or provider behind an account (ADR 0028 amendment): an id from INSTITUTION_IDS in @trace/shared/institutions, or null.
ALTER TABLE `accounts` ADD `institution` text;--> statement-breakpoint
-- Backfill from the name, only for the clearest hints on bank, savings and card accounts; the rest stay null.
-- Whole words only: the name is lower-cased, - _ . , ( ) / & become spaces and it is padded with spaces, so
-- "HDFC-Card" matches ' hdfc ' and "Taxis Wallet" does not match ' axis '.
-- updated_at is left alone so no open form reads this as a change made on another device.
UPDATE `accounts` SET `institution` = CASE
    WHEN ' ' || lower(replace(replace(replace(replace(replace(replace(replace(replace(`name`, '-', ' '), '_', ' '), '.', ' '), ',', ' '), '(', ' '), ')', ' '), '/', ' '), '&', ' ')) || ' ' LIKE '% hdfc %' THEN 'hdfc'
    WHEN ' ' || lower(replace(replace(replace(replace(replace(replace(replace(replace(`name`, '-', ' '), '_', ' '), '.', ' '), ',', ' '), '(', ' '), ')', ' '), '/', ' '), '&', ' ')) || ' ' LIKE '% icici %' THEN 'icici'
    WHEN ' ' || lower(replace(replace(replace(replace(replace(replace(replace(replace(`name`, '-', ' '), '_', ' '), '.', ' '), ',', ' '), '(', ' '), ')', ' '), '/', ' '), '&', ' ')) || ' ' LIKE '% sbi %' THEN 'sbi'
    WHEN ' ' || lower(replace(replace(replace(replace(replace(replace(replace(replace(`name`, '-', ' '), '_', ' '), '.', ' '), ',', ' '), '(', ' '), ')', ' '), '/', ' '), '&', ' ')) || ' ' LIKE '% axis %' THEN 'axis'
    WHEN ' ' || lower(replace(replace(replace(replace(replace(replace(replace(replace(`name`, '-', ' '), '_', ' '), '.', ' '), ',', ' '), '(', ' '), ')', ' '), '/', ' '), '&', ' ')) || ' ' LIKE '% kotak %' THEN 'kotak'
    WHEN ' ' || lower(replace(replace(replace(replace(replace(replace(replace(replace(`name`, '-', ' '), '_', ' '), '.', ' '), ',', ' '), '(', ' '), ')', ' '), '/', ' '), '&', ' ')) || ' ' LIKE '% idfc %' THEN 'idfc'
    WHEN ' ' || lower(replace(replace(replace(replace(replace(replace(replace(replace(`name`, '-', ' '), '_', ' '), '.', ' '), ',', ' '), '(', ' '), ')', ' '), '/', ' '), '&', ' ')) || ' ' LIKE '% indusind %' THEN 'indusind'
    WHEN ' ' || lower(replace(replace(replace(replace(replace(replace(replace(replace(`name`, '-', ' '), '_', ' '), '.', ' '), ',', ' '), '(', ' '), ')', ' '), '/', ' '), '&', ' ')) || ' ' LIKE '% amex %'
      OR ' ' || lower(replace(replace(replace(replace(replace(replace(replace(replace(`name`, '-', ' '), '_', ' '), '.', ' '), ',', ' '), '(', ' '), ')', ' '), '/', ' '), '&', ' ')) || ' ' LIKE '% american express %' THEN 'amex'
    WHEN ' ' || lower(replace(replace(replace(replace(replace(replace(replace(replace(`name`, '-', ' '), '_', ' '), '.', ' '), ',', ' '), '(', ' '), ')', ' '), '/', ' '), '&', ' ')) || ' ' LIKE '% hsbc %' THEN 'hsbc'
  END
WHERE `type` IN ('bank', 'savings', 'credit_card') AND `institution` IS NULL;--> statement-breakpoint
-- A credit line that already holds cards of two banks after the guess (a wrong guess, or an old mistake) is not
-- made to look mixed: every card on it goes back to no bank, which the shared-limit rule allows.
UPDATE `accounts` SET `institution` = NULL
WHERE `type` = 'credit_card' AND `id` IN (
  SELECT `account_id` FROM `account_cards` WHERE `credit_line_id` IN (
    SELECT c.`credit_line_id` FROM `account_cards` c JOIN `accounts` a ON a.`id` = c.`account_id`
    WHERE a.`institution` IS NOT NULL
    GROUP BY c.`credit_line_id` HAVING count(DISTINCT a.`institution`) > 1
  )
);
